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

        function exec_report = execute_solution(obj, solve_res, initial_colors, desired_colors)
            % EXECUTE_SOLUTION Executes all transfers in solve_res on the board
            % via 0° rotations and verifies every pickup and drop with VisionSystem.
            angles = [0, 60, 120, 180, 240, 300];
            N = 6;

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

            % Reconstruct and execute each step from washer_algorithm
            for s = 1:numel(solve_res.steps)
                step = solve_res.steps(s);
                cb = step.cost_breakdown;
                target_pos = cb.target_pos;
                init_pos = cb.current_pos;
                occupant = phys_board{target_pos};

                if strcmp(occupant, 'empty')
                    % Direct single-washer transfer: init_pos -> target_pos
                    theta_offset = obj.perform_single_transfer( ...
                        init_pos, target_pos, cb.washer, theta_offset, bg_frame);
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
                        target_pos, empty_pos, occupant, theta_offset, bg_frame);
                    phys_board{empty_pos} = occupant;
                    phys_board{target_pos} = 'empty';
                    transfers_executed = transfers_executed + 1;
                    verifications_passed = verifications_passed + 2;

                    % 2. Move chosen washer from init_pos to target_pos
                    theta_offset = obj.perform_single_transfer( ...
                        init_pos, target_pos, cb.washer, theta_offset, bg_frame);
                    phys_board{init_pos} = 'empty';
                    phys_board{target_pos} = cb.washer;
                    transfers_executed = transfers_executed + 1;
                    verifications_passed = verifications_passed + 2;
                end
            end

            % Final turntable alignment rotation:
            % Align reference_washer in phys_board with its exact desired angle in final_def_board
            ref_washer = solve_res.reference_washer;
            ref_phys_slot = find(strcmp(phys_board, ref_washer), 1);
            ref_desired_slot = find(strcmp(final_def_board, ref_washer), 1);

            if ~isempty(ref_phys_slot) && ~isempty(ref_desired_slot)
                current_world_ang = mod((ref_phys_slot - 1) * 60 + theta_offset, 360);
                desired_world_ang = (ref_desired_slot - 1) * 60;
                align_rot = MoveExecutor.shortest_rotation(desired_world_ang - current_world_ang);
                if align_rot ~= 0
                    fprintf('[MOVE EXECUTOR] Final alignment rotation: rotating board by %d° to match target angles.\n', align_rot);
                    obj.board_controller.rotate_board(align_rot);
                    theta_offset = mod(theta_offset + align_rot, 360);
                    obj.notify_frame_update();
                end
            end

            % Final CV board read to confirm completed state
            final_frame = obj.board_controller.get_frame();
            [final_slot_colors, final_valid_washers, ~, ~] = obj.vision_system.read_board(final_frame, bg_frame, true);
            obj.notify_frame_update(final_frame, final_valid_washers);

            exec_report = struct( ...
                'transfers_executed', transfers_executed, ...
                'verifications_passed', verifications_passed, ...
                'final_slot_colors', {final_slot_colors}, ...
                'final_valid_washers', final_valid_washers, ...
                'net_rotation_deg', theta_offset);
        end

        function theta_offset = perform_single_transfer(obj, src_slot, dst_slot, washer_color, theta_offset, bg_frame)
            % PERFORM_SINGLE_TRANSFER Rotates src_slot to 0°, picks up washer_color,
            % verifies 0° is 'empty', rotates dst_slot to 0°, drops washer_color,
            % and verifies 0° reads washer_color.

            % 1. Rotate source slot to 0°
            src_world_ang = mod((src_slot - 1) * 60 + theta_offset, 360);
            rot_to_pickup = MoveExecutor.shortest_rotation(-src_world_ang);
            fprintf('\n[MOVE EXECUTOR] Picking up "%s" (currently at %d°): rotating by %d° to 0°...\n', ...
                washer_color, src_world_ang, rot_to_pickup);
            if rot_to_pickup ~= 0
                obj.board_controller.rotate_board(rot_to_pickup);
                theta_offset = mod(theta_offset + rot_to_pickup, 360);
            end

            % 2. Pick up washer at 0°
            obj.board_controller.move_arm('down');
            obj.board_controller.activate_magnet('on');
            obj.board_controller.move_arm('up');

            % 3. Verify 0° slot now reads 'empty'
            frame_after_pickup = obj.board_controller.get_frame();
            [~, ~, ~, valid_w_pickup] = obj.vision_system.verify_slot_at_zero( ...
                frame_after_pickup, bg_frame, 'empty', sprintf('Pickup of "%s"', washer_color));
            obj.notify_frame_update(frame_after_pickup, valid_w_pickup);

            % 4. Rotate destination slot to 0°
            dst_world_ang = mod((dst_slot - 1) * 60 + theta_offset, 360);
            rot_to_drop = MoveExecutor.shortest_rotation(-dst_world_ang);
            fprintf('[MOVE EXECUTOR] Dropping "%s" into target slot (currently at %d°): rotating by %d° to 0°...\n', ...
                washer_color, dst_world_ang, rot_to_drop);
            if rot_to_drop ~= 0
                obj.board_controller.rotate_board(rot_to_drop);
                theta_offset = mod(theta_offset + rot_to_drop, 360);
            end

            % 5. Drop washer at 0°
            obj.board_controller.move_arm('down');
            obj.board_controller.activate_magnet('off');
            obj.board_controller.move_arm('up');

            % 6. Verify 0° slot now reads washer_color
            frame_after_drop = obj.board_controller.get_frame();
            [~, ~, ~, valid_w_drop] = obj.vision_system.verify_slot_at_zero( ...
                frame_after_drop, bg_frame, washer_color, sprintf('Drop-off of "%s"', washer_color));
            obj.notify_frame_update(frame_after_drop, valid_w_drop);
        end

        function notify_frame_update(obj, frame, valid_washers)
            % NOTIFY_FRAME_UPDATE Invokes optional UI callback to refresh video display.
            if ~isempty(obj.frame_update_callback) && isa(obj.frame_update_callback, 'function_handle')
                if nargin < 2 || isempty(frame)
                    frame = obj.board_controller.get_frame();
                end
                if nargin < 3
                    valid_washers = [];
                end
                try
                    obj.frame_update_callback(frame, valid_washers);
                catch
                end
            end
        end
    end

    methods (Static)
        function d = circular_dist(i, j, N)
            d = min(abs(i - j), N - abs(i - j));
        end

        function deg = shortest_rotation(raw_deg)
            % SHORTEST_ROTATION Normalizes an angle to [-180, 180] degrees in 60° increments.
            deg = mod(round(double(raw_deg)), 360);
            if deg > 180
                deg = deg - 360;
            end
        end
    end
end
