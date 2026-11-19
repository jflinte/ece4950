classdef MoveExecutor < handle
    % MOVEEXECUTOR Orchestrates physical/simulated piece movement through the
    % 0° pickup/drop-off zone and executes step-by-step CV verification.
    %
    % Because pickups and drops physically occur at 0°, MoveExecutor translates
    % each solver step into turntable rotations so:
    %   1. The source slot is rotated to 0° for pickup.
    %   2. The arm lowers, magnet turns on, and arm raises.
    %   3. CV verification confirms the 0° slot now reads 'empty'.
    %   4. The destination slot is rotated to 0° for drop-off.
    %   5. The arm lowers, magnet turns off, and arm raises.
    %   6. CV verification confirms the 0° slot now reads the placed washer color.
    %   7. After all transfers, a final turntable alignment rotation brings all
    %      washers to their exact desired target angles (0°..300°).

    properties
        board_controller = []
        vision_system = []
        game_state = []
        config = []
        frame_update_callback = []
        alignment_checks = 0
        alignment_corrections = 0
    end

    properties (SetAccess = private)
        cancel_requested = false
    end

    methods
        function obj = MoveExecutor(board_controller, vision_system, game_state, config_mgr)
            % MOVEEXECUTOR Construct a MoveExecutor bound to controller, vision, and state.
            obj.board_controller = board_controller;
            obj.vision_system = vision_system;
            obj.game_state = game_state;
            if nargin >= 4 && ~isempty(config_mgr)
                obj.config = config_mgr;
            elseif ~isempty(game_state) && ~isempty(game_state.config)
                obj.config = game_state.config;
            else
                obj.config = ConfigManager('config_simulation.json');
            end
        end

        function request_cancel(obj)
            % Sticky: never reset at solve entry, including a close during drawnow.
            % The active controller command finishes; recovery issues no commands.
            obj.cancel_requested = true;
        end

        function check_cancelled(obj)
            if obj.cancel_requested
                error('MoveExecutor:Cancelled', ...
                    'Solve cancelled. Arm and magnet retained; manual recovery required.');
            end
        end

        function exec_report = execute_solution(obj, solve_res, initial_colors, desired_colors)
            % EXECUTE_SOLUTION Executes all transfers in solve_res on the board
            % via 0° rotations and verifies every pickup and drop with VisionSystem.
            obj.check_cancelled();
            angles = [0, 60, 120, 180, 240, 300];
            N = 6;
            obj.alignment_checks = 0;
            obj.alignment_corrections = 0;

            % Track physical turntable slots S_1..S_6
            % At start of execution, S_k is at world angle angles(k) = (k-1)*60°
            phys_board = cell(1, N);
            final_def_board = cell(1, N);
            for k = 1:N
                [c_init, ~] = GameState.parse_pair(initial_colors{k}, angles(k));
                [c_des, ~]  = GameState.parse_pair(desired_colors{k}, angles(k));
                phys_board{k} = c_init;
                final_def_board{k} = c_des;
            end

            % Track cumulative rotation offset applied during this solve sequence
            % Physical slot S_k is currently located at world angle:
            %   alpha_k = mod((k - 1)*60 + theta_offset, 360)
            theta_offset = 0;

            transfers_executed = 0;
            verifications_passed = 0;
            bg_frame = obj.board_controller.background_frame;

            % READ BOARD snaps to the nearest slot and can accept a common
            % offset beyond the normal tracking window. Acquire that pose
            % once, then normalize it before any planned move or descent.
            [theta_offset, ~] = obj.rotate_and_align( ...
                phys_board, theta_offset, 0, bg_frame, obj.config.rotation_alignment, true, 'Initial alignment');

            % Reconstruct and execute each step from washer_algorithm
            for s = 1:numel(solve_res.steps)
                step = solve_res.steps(s);
                cb = step.cost_breakdown;
                target_pos = cb.target_pos;
                init_pos = cb.current_pos;
                occupant = phys_board{target_pos};
                step_label = sprintf('Move step %d',s);

                if strcmp(occupant, 'empty')
                    % Direct single-washer transfer: init_pos -> target_pos
                    theta_offset = obj.perform_single_transfer( ...
                        init_pos, target_pos, cb.washer, theta_offset, bg_frame, phys_board, step_label);
                    phys_board{init_pos} = 'empty';
                    phys_board{target_pos} = cb.washer;
                    transfers_executed = transfers_executed + 1;
                    verifications_passed = verifications_passed + 2;
                else
                    % Two-transfer step:
                    % 1. Evacuate occupant at target_pos to nearest empty slot
                    empty_slots = find(strcmp(phys_board, 'empty'));
                    [~, best_e_idx] = min(MoveExecutor.circular_dist(target_pos, empty_slots, N));
                    empty_pos = empty_slots(best_e_idx);

                    theta_offset = obj.perform_single_transfer( ...
                        target_pos, empty_pos, occupant, theta_offset, bg_frame, phys_board, step_label);
                    phys_board{empty_pos} = occupant;
                    phys_board{target_pos} = 'empty';
                    transfers_executed = transfers_executed + 1;
                    verifications_passed = verifications_passed + 2;

                    % 2. Move chosen washer from init_pos to target_pos
                    theta_offset = obj.perform_single_transfer( ...
                        init_pos, target_pos, cb.washer, theta_offset, bg_frame, phys_board, step_label);
                    phys_board{init_pos} = 'empty';
                    phys_board{target_pos} = cb.washer;
                    transfers_executed = transfers_executed + 1;
                    verifications_passed = verifications_passed + 2;
                end
            end

            % Match the complete layout: repeated colors do not identify a
            % unique physical reference washer. Prefer the shortest remaining
            % rotation, retaining ascending slot order for exact ties.
            align_rot = NaN;
            for shift = 0:(N-1)
                if isequal(circshift(phys_board,shift),final_def_board)
                    candidate_rot = MoveExecutor.shortest_rotation(shift*60-theta_offset);
                    if isnan(align_rot) || abs(candidate_rot) < abs(align_rot)
                        align_rot = candidate_rot;
                    end
                end
            end
            if isnan(align_rot)
                error('MoveExecutor:FinalStateMismatch', ...
                    ['Final physical layout cannot be rotated to the requested layout. ' ...
                    'Tracked layout at nominal orientation %.3f degrees: %s. Expected layout: %s. ' ...
                    'Detected angle unavailable, signed difference unavailable.'], ...
                    theta_offset, VisionSystem.describe_layout(phys_board,angles+theta_offset), ...
                    VisionSystem.describe_layout(final_def_board,angles));
            end
            [theta_offset, ~] = obj.rotate_and_align( ...
                phys_board, theta_offset, align_rot, bg_frame, obj.config.rotation_alignment, false, 'Final alignment');

            % Final CV board read to confirm completed state
            final_context = sprintf('Final layout verification. Expected layout: %s', ...
                VisionSystem.describe_layout(final_def_board,angles));
            vision_limit = obj.config.execution_retries.vision_rechecks;
            for rechecks = 0:vision_limit
                final_frame = obj.capture_phase_frame(final_context);
                try
                    [final_slot_colors, final_valid_washers] = obj.vision_system.read_board(final_frame, bg_frame, true);
                catch cause
                    MoveExecutor.rethrow_with_context(cause,final_context);
                end
                obj.notify_frame_update(final_frame, final_valid_washers);
                missing_washer = MoveExecutor.is_incomplete_layout(final_slot_colors, final_def_board);
                if ~missing_washer, break; end
            end
            if ~isequal(reshape(final_slot_colors,1,[]), final_def_board)
                expected_angles = MoveExecutor.match_unique_colors( ...
                    final_valid_washers,final_def_board,angles);
                error('MoveExecutor:FinalStateMismatch', ...
                    '%s. Observed snapped slots: %s. %s%s', final_context, ...
                    VisionSystem.describe_layout(final_slot_colors,angles), ...
                    VisionSystem.describe_detections(final_valid_washers,expected_angles,true), ...
                    MoveExecutor.describe_vision_rechecks(rechecks,missing_washer));
            end
            obj.check_cancelled();
            exec_report = struct( ...
                'transfers_executed', transfers_executed, ...
                'verifications_passed', verifications_passed, ...
                'final_slot_colors', {final_slot_colors}, ...
                'final_valid_washers', final_valid_washers, ...
                'net_rotation_deg', theta_offset, ...
                'alignment_checks', obj.alignment_checks, ...
                'alignment_corrections', obj.alignment_corrections);
        end

        function theta_offset = perform_single_transfer(obj, src_slot, dst_slot, washer_color, theta_offset, bg_frame, phys_board, step_label)
            % PERFORM_SINGLE_TRANSFER Rotates src_slot to 0°, picks up washer_color,
            % verifies 0° is 'empty', rotates dst_slot to 0°, drops washer_color,
            % and verifies 0° reads washer_color.
            obj.check_cancelled();
            if nargin < 8
                step_label = 'Transfer';
            end
            src_world_ang = mod((src_slot - 1) * 60 + theta_offset, 360);
            dst_world_ang = mod((dst_slot - 1) * 60 + theta_offset, 360);
            if nargin < 7 || isempty(phys_board)
                % Compatibility for direct callers: recover physical slot identity
                % from a fresh world-indexed board read at this nominal orientation.
                context = sprintf('%s initial board read. Expected "%s" at %.3f degrees and empty at %.3f degrees', ...
                    step_label,washer_color,src_world_ang,dst_world_ang);
                frame = obj.capture_phase_frame(context);
                try
                    slots = obj.vision_system.read_board(frame,bg_frame,true);
                catch cause
                    MoveExecutor.rethrow_with_context(cause,context);
                end
                phys_board = circshift(reshape(slots,1,[]),-round(theta_offset/60));
            end
            phys_board = reshape(phys_board,1,[]);
            if ~strcmp(phys_board{src_slot},washer_color) || ...
                    ~strcmp(phys_board{dst_slot},'empty') || src_slot == dst_slot
                error('MoveExecutor:InvalidTransfer', ...
                    ['%s requires distinct source and destination slots. ' ...
                    'Expected "%s" at nominal source %.3f degrees and empty at nominal destination %.3f degrees. ' ...
                    'Tracked source "%s", tracked destination "%s". ' ...
                    'Detected angle unavailable, signed difference unavailable.'], ...
                    step_label,washer_color,src_world_ang,dst_world_ang,phys_board{src_slot},phys_board{dst_slot});
            end
            % Candidate compensation stays local until all transfer postconditions pass.
            candidate = obj.config.rotation_alignment;

            % 1. Rotate source slot to 0° and visually align before descent.
            rot_to_pickup = MoveExecutor.shortest_rotation(-src_world_ang);
            fprintf('\n[MOVE EXECUTOR] Picking up "%s" (currently at %d°): rotating by %d° to 0°...\n', ...
                washer_color, src_world_ang, rot_to_pickup);
            [theta_offset, candidate] = obj.rotate_and_align( ...
                phys_board, theta_offset, rot_to_pickup, bg_frame, candidate, false, ...
                sprintf('%s pickup alignment for "%s"',step_label,washer_color));

            % 2-3. Only a washer confirmed on the source slot can authorize a retry.
            after_pickup = phys_board;
            after_pickup{src_slot} = 'empty';
            pickup_limit = obj.config.execution_retries.pickup_retries;
            for retries = 0:pickup_limit
                if retries > 0
                    [theta_offset, candidate] = obj.rotate_and_align( ...
                        phys_board, theta_offset, 0, bg_frame, candidate, false, ...
                        sprintf('%s pickup retry %d alignment for "%s"',step_label,retries,washer_color));
                    obj.check_cancelled();
                    obj.board_controller.activate_magnet('off');
                end
                obj.check_cancelled();
                obj.board_controller.move_arm('down');
                obj.check_cancelled();
                obj.board_controller.activate_magnet('on');
                obj.check_cancelled();
                obj.board_controller.move_arm('up');
                obj.check_cancelled();
                shift = round(theta_offset/60);
                picked_up = obj.verify_transfer_slot(bg_frame,circshift(after_pickup,shift), ...
                    step_label,sprintf('Pickup of "%s"',washer_color),circshift(phys_board,shift));
                if picked_up, break; end
            end
            if ~picked_up
                error('MoveExecutor:PickupFailed', ...
                    '%s. Pickup of "%s" failed after %d pickup retries. The washer was still detected at 0 degrees.', ...
                    step_label,washer_color,retries);
            end
            phys_board = after_pickup;

            % 4. Rotate destination slot to 0°
            dst_world_ang = mod((dst_slot - 1) * 60 + theta_offset, 360);
            rot_to_drop = MoveExecutor.shortest_rotation(-dst_world_ang);
            fprintf('[MOVE EXECUTOR] Dropping "%s" into target slot (currently at %d°): rotating by %d° to 0°...\n', ...
                washer_color, dst_world_ang, rot_to_drop);
            [theta_offset, candidate] = obj.rotate_and_align( ...
                phys_board, theta_offset, rot_to_drop, bg_frame, candidate, false, ...
                sprintf('%s drop-off alignment for "%s"',step_label,washer_color));

            % 5. Drop washer at 0°
            obj.check_cancelled();
            obj.board_controller.move_arm('down');
            obj.check_cancelled();
            obj.board_controller.activate_magnet('off');
            obj.check_cancelled();
            obj.board_controller.move_arm('up');
            obj.check_cancelled();
            % 6. Verify 0° slot now reads washer_color
            phys_board{dst_slot} = washer_color;
            obj.verify_transfer_slot(bg_frame,circshift(phys_board,round(theta_offset/60)), ...
                step_label,sprintf('Drop-off of "%s"',washer_color));
            % A controller can explicitly simulate while sharing a live config.
            % Its synthetic observations must not alter that hardware calibration,
            % even in memory. Normal simulation configs may still learn in memory.
            obj.check_cancelled();
            actual_simulation = obj.board_controller.is_simulation;
            if ~actual_simulation || obj.config.simulation
                alignment = obj.config.rotation_alignment;
                alignment.positive_bias_deg = candidate.positive_bias_deg;
                alignment.negative_bias_deg = candidate.negative_bias_deg;
                obj.config.rotation_alignment = alignment;
                if ~actual_simulation
                    obj.check_cancelled();
                    obj.config.persist_rotation_biases();
                    obj.check_cancelled();
                end
            end
        end

        function [theta_offset, candidate] = rotate_and_align(obj, phys_board, theta_offset, rotation, bg_frame, candidate, initial_acquisition, phase)
            % ROTATE_AND_ALIGN Keeps nominal slot orientation separate from
            % command compensation and measured physical residual. Invalid
            % measurements never authorize either corrective motion or descent.
            obj.check_cancelled();
            if nargin < 7, initial_acquisition = false; end
            if nargin < 8, phase = 'Board alignment'; end
            before = obj.capture_alignment(phys_board, theta_offset, bg_frame, ...
                initial_acquisition, phase);
            measurement = before;
            if rotation ~= 0
                key = 'positive_bias_deg';
                if rotation < 0, key = 'negative_bias_deg'; end
                command = rotation + candidate.(key);
                obj.check_cancelled();
                obj.board_controller.rotate_board(command);
                obj.check_cancelled();
                theta_offset = mod(theta_offset + rotation,360);
                measurement = obj.capture_alignment(phys_board, theta_offset, bg_frame, ...
                    false, [phase ' after nominal rotation'], true);
                move_error = MoveExecutor.shortest_rotation( ...
                    measurement.residual_deg - before.residual_deg);
                learned = candidate.(key) - candidate.learning_rate * move_error;
                limit = candidate.compensation_bound_deg;
                candidate.(key) = max(-limit,min(limit,learned));
            end
            corrections = 0;
            reason = 'Correction limit reached.';
            for attempt = 0:candidate.max_corrections
                obj.check_cancelled();
                if ~measurement.recovered && measurement.mean_abs_residual_deg <= candidate.tolerance_deg
                    fprintf('[CV ALIGNMENT] Verified average error %.3f degrees (%d corrections).\n', ...
                        measurement.mean_abs_residual_deg,attempt);
                    return;
                end
                if attempt == candidate.max_corrections, break; end
                if abs(measurement.residual_deg) <= eps(360)
                    reason = 'Washer errors do not indicate a board rotation to correct.';
                    break;
                end
                correction = max(-candidate.max_correction_deg, ...
                    min(candidate.max_correction_deg,-measurement.residual_deg));
                obj.check_cancelled();
                obj.board_controller.rotate_board(correction);
                obj.check_cancelled();
                obj.alignment_corrections = obj.alignment_corrections + 1;
                corrections = attempt + 1;
                previous = measurement;
                measurement = obj.capture_alignment(phys_board, theta_offset, bg_frame, ...
                    false, sprintf('%s after correction %d',phase,corrections), previous.recovered);
                if measurement.recovered && ...
                        abs(measurement.residual_deg) >= abs(previous.residual_deg) - eps(360)
                    reason = sprintf('Shared-offset recovery did not converge (%.3f to %.3f degrees).', ...
                        previous.residual_deg,measurement.residual_deg);
                    break;
                end
            end
            error('MoveExecutor:AlignmentFailed', ...
                ['%s failed after %d corrections (maximum %.3f degrees per correction). %s ' ...
                'Average absolute difference %.3f degrees, tolerance %.3f degrees. ' ...
                'Board rotation estimate %.3f degrees, average fit deviation %.3f degrees, ' ...
                'largest absolute difference %.3f degrees. %s. %s'], ...
                phase,corrections,candidate.max_correction_deg,reason,measurement.mean_abs_residual_deg, ...
                candidate.tolerance_deg,measurement.residual_deg,measurement.fit_error_deg, ...
                measurement.max_abs_residual_deg,MoveExecutor.describe_expected_alignment(phys_board,theta_offset), ...
                MoveExecutor.describe_measured_alignment(measurement));
        end

        function measurement = capture_alignment(obj, phys_board, theta_offset, bg_frame, initial_acquisition, phase, allow_recovery)
            % Strict capture prevents a hardware camera failure from being
            % mistaken for a successful synthetic measurement.
            if nargin < 5, initial_acquisition = false; end
            if nargin < 6, phase = 'Board alignment'; end
            if nargin < 7, allow_recovery = false; end
            context = sprintf('%s. %s',phase,MoveExecutor.describe_expected_alignment(phys_board,theta_offset));
            vision_limit = obj.config.execution_retries.vision_rechecks;
            for rechecks = 0:vision_limit
                frame = obj.capture_phase_frame(context);
                try
                    measurement = obj.vision_system.measure_alignment( ...
                        frame,bg_frame,phys_board,theta_offset,initial_acquisition,allow_recovery);
                catch cause
                    MoveExecutor.rethrow_with_context(cause,context);
                end
                obj.check_cancelled();
                valid_washers = [];
                if isfield(measurement,'valid_washers')
                    valid_washers = measurement.valid_washers;
                end
                obj.notify_frame_update(frame, valid_washers);
                obj.alignment_checks = obj.alignment_checks + 1;
                missing_washer = ~measurement.valid && ...
                    MoveExecutor.has_detection_shortfall(valid_washers,phys_board);
                if ~missing_washer, break; end
            end
            if ~measurement.valid
                settings = obj.config.rotation_alignment;
                association = sprintf('at most %.3f degrees',settings.association_limit_deg);
                if initial_acquisition
                    association = 'less than 30 degrees';
                end
                error('MoveExecutor:AlignmentUnobservable', ...
                    ['%s. Cannot verify board alignment. %s Alignment tolerance %.3f degrees, ' ...
                    'association limit %s. %s%s'], ...
                    context,measurement.reason,settings.tolerance_deg,association, ...
                    MoveExecutor.describe_measured_alignment(measurement), ...
                    MoveExecutor.describe_vision_rechecks(rechecks,missing_washer));
            end
        end

        function notify_frame_update(obj, frame, valid_washers)
            % NOTIFY_FRAME_UPDATE Cancellation must escape callback error isolation.
            obj.check_cancelled();
            if ~isempty(obj.frame_update_callback) && isa(obj.frame_update_callback, 'function_handle')
                if nargin < 2 || isempty(frame)
                    obj.check_cancelled();
                    frame = obj.board_controller.get_frame();
                    obj.check_cancelled();
                end
                if nargin < 3
                    valid_washers = [];
                end
                try
                    obj.frame_update_callback(frame, valid_washers);
                catch
                end
            end
            obj.check_cancelled();
        end
    end

    methods (Access = private)
        function verified = verify_transfer_slot(obj, bg_frame, expected_layout, step_label, action, before_pickup)
            if nargin < 6, before_pickup = {}; end
            context = sprintf('%s, %s verification. Expected "%s" at reference angle 0.000 degrees', ...
                step_label,action,expected_layout{1});
            vision_limit = obj.config.execution_retries.vision_rechecks;
            for rechecks = 0:vision_limit
                frame = obj.capture_phase_frame(context);
                try
                    [~, ~, observed, washers, mismatch] = obj.vision_system.verify_slot_at_zero( ...
                        frame,bg_frame,expected_layout{1},action,true);
                catch cause
                    MoveExecutor.rethrow_with_context(cause,context);
                end
                obj.notify_frame_update(frame,washers);
                observed = reshape(observed,1,[]);
                if isequal(observed,expected_layout)
                    verified = true;
                    return;
                end
                if isequal(observed,before_pickup) && ...
                        (~isstruct(washers) || nnz([washers.snapped_angle] == 0) == 1)
                    verified = false;
                    return;
                end
                missing_washer = MoveExecutor.is_incomplete_layout(observed,expected_layout) || ...
                    (~isempty(before_pickup) && MoveExecutor.is_incomplete_layout(observed,before_pickup));
                if ~missing_washer, break; end
            end
            angles = (0:5)*60;
            detail = sprintf('Expected layout: %s. Observed snapped slots: %s. %s', ...
                VisionSystem.describe_layout(expected_layout,angles), ...
                VisionSystem.describe_layout(observed,angles), ...
                VisionSystem.describe_detections(washers));
            if ~isempty(mismatch), detail = mismatch.message; end
            error('VisionSystem:VerificationFailed','%s. %s%s',context,detail, ...
                MoveExecutor.describe_vision_rechecks(rechecks,missing_washer));
        end

        function frame = capture_phase_frame(obj, context)
            obj.check_cancelled();
            try
                frame = obj.board_controller.get_frame(true);
            catch cause
                MoveExecutor.rethrow_with_context(cause,sprintf( ...
                    '%s. Detected angle unavailable, signed difference unavailable',context));
            end
            obj.check_cancelled();
        end
    end

    methods (Static, Access = private)
        function missing = is_incomplete_layout(observed, expected)
            observed = reshape(observed,1,[]);
            absent = strcmp(observed,'empty');
            matches = strcmp(observed,expected);
            missing = all(absent | matches) && any(absent & ~matches);
        end

        function missing = has_detection_shortfall(washers, expected)
            expected = expected(~strcmp(expected,'empty'));
            missing = false;
            if ~isstruct(washers) || ~isfield(washers,'color_name') || ...
                    numel(washers) >= numel(expected)
                return;
            end
            for color = {washers.color_name}
                index = find(strcmp(expected,color{1}),1);
                if isempty(index), return; end
                expected(index) = [];
            end
            missing = true;
        end

        function detail = describe_vision_rechecks(rechecks, missing_washer)
            detail = '';
            if missing_washer
                detail = sprintf(' An expected washer remained undetected after %d vision rechecks.',rechecks);
            elseif rechecks > 0
                detail = sprintf(' The check failed after %d vision rechecks.',rechecks);
            end
        end

        function expected_angles = match_unique_colors(washers, colors, angles)
            expected_angles = nan(1,numel(washers));
            if ~isstruct(washers) || ~isfield(washers,'color_name')
                return;
            end
            detected_colors = {washers.color_name};
            for k = 1:numel(washers)
                same_color = strcmp(colors,detected_colors{k});
                if nnz(same_color) == 1 && nnz(strcmp(detected_colors,detected_colors{k})) == 1
                    expected_angles(k) = angles(same_color);
                end
            end
        end

        function description = describe_expected_alignment(colors, nominal_angle)
            description = sprintf('Nominal orientation %.3f degrees. Expected layout: %s', ...
                nominal_angle,VisionSystem.describe_layout(colors,(0:5)*60+nominal_angle));
        end

        function description = describe_measured_alignment(measurement)
            washers = [];
            matched_angles = [];
            if isfield(measurement,'valid_washers')
                washers = measurement.valid_washers;
            end
            if isfield(measurement,'matched_angles_deg')
                matched_angles = measurement.matched_angles_deg;
            end
            description = VisionSystem.describe_detections(washers,matched_angles);
        end

        function rethrow_with_context(cause, context)
            if strcmp(cause.identifier,'MoveExecutor:Cancelled')
                rethrow(cause);
            end
            exception = MException(cause.identifier,'%s. %s',context,cause.message);
            throwAsCaller(addCause(exception,cause));
        end
    end

    methods (Static)
        function d = circular_dist(i, j, N)
            d = min(abs(i - j), N - abs(i - j));
        end

        function deg = shortest_rotation(raw_deg)
            % SHORTEST_ROTATION Preserves fractional angular measurements.
            deg = mod(double(raw_deg), 360);
            if deg > 180
                deg = deg - 360;
            end
        end
    end
end
