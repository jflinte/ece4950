classdef VisionSystem < handle
    % VISIONSYSTEM Modular computer vision board reader, washer qualifier,
    % and step-by-step pickup/drop verification engine.
    %
    % Responsibilities:
    %   - Uses GameState as the single source of truth for washer quantization colors
    %   - Filters detected blobs against ConfigManager washer qualification bounds
    %     (area_min, area_max, color_threshold)
    %   - Prints terminal warnings when non-qualifying objects are detected
    %   - Returns only valid washers for video stream overlay
    %   - Throws an error (VisionSystem:TooManyWashers) if >= 6 washers are detected
    %   - Verifies expected board state after every piece pickup and drop at 0°

    properties
        game_state = []
        config = []
        angles = [0, 60, 120, 180, 240, 300]
    end

    methods
        function obj = VisionSystem(game_state, config_mgr)
            % VISIONSYSTEM Construct a VisionSystem bound to GameState and ConfigManager.
            if nargin >= 1 && ~isempty(game_state)
                obj.game_state = game_state;
            else
                obj.game_state = GameState();
            end

            if nargin >= 2 && ~isempty(config_mgr)
                obj.config = config_mgr;
            elseif ~isempty(obj.game_state.config)
                obj.config = obj.game_state.config;
            else
                obj.config = ConfigManager('config_simulation.json');
            end

            if ~isempty(obj.game_state.available_positions)
                obj.angles = obj.game_state.available_positions;
            elseif ~isempty(obj.config.board_geometry) && isfield(obj.config.board_geometry, 'angles')
                obj.angles = obj.config.board_geometry.angles;
            end
        end

        function [slot_colors, valid_washers, rejected_objects, imgs] = read_board(obj, frame, bg_frame, quiet_mode)
            % READ_BOARD Runs CV detection, qualifies washers, checks max washer count,
            % and maps valid washers to the 6 radial slot angles (0°..300°).
            if nargin < 4 || isempty(quiet_mode)
                quiet_mode = false;
            end

            [img_h, img_w, ~] = size(frame);
            cx = img_w / 2;
            cy = img_h / 2;
            ref_point_1 = [cx, cy];
            ref_offset_deg = obj.config.board_geometry.reference_axis_deg;
            radius = img_w / 2;
            ref_point_2 = [cx + radius * cosd(ref_offset_deg), ...
               cy - radius * sind(ref_offset_deg)];

            % 1. Run image_processing with configured CV parameters
            cv_opts = obj.config.cv_pipeline;
            try
                [raw_objects, imgs] = image_processing.get_objects_from_image(bg_frame, frame, cv_opts);
            catch cause
                exception = MException(cause.identifier, ...
                    ['Board read failed. Detected angle unavailable, expected angle unavailable, ' ...
                    'signed difference unavailable. %s'],cause.message);
                throwAsCaller(addCause(exception,cause));
            end

            % 2. Obtain canonical colors from GameState (single source of truth)
            [washer_matrix, w_names] = obj.game_state.get_quantization_colors();

            % 3. Qualification bounds from configuration
            wq = obj.config.washer_qualification;
            area_min = wq.area_min;
            area_max = wq.area_max;
            color_threshold = wq.color_threshold;
            max_washers = wq.max_washers;

            slot_colors = repmat({'empty'}, 1, numel(obj.angles));
            valid_washers = struct('area', {}, 'x', {}, 'y', {}, 'bbox', {}, ...
                'pixel_idx', {}, 'rgb_mean', {}, 'color_name', {}, ...
                'quantized_rgb', {}, 'color_distance', {}, 'angle', {}, 'snapped_angle', {});
            rejected_objects = struct('area', {}, 'x', {}, 'y', {}, 'bbox', {}, ...
                'pixel_idx', {}, 'rgb_mean', {}, 'color_name', {}, ...
                'quantized_rgb', {}, 'color_distance', {}, 'reason', {});

            for idx = 1:numel(raw_objects)
                cand = raw_objects(idx);
                [color_dist, q_color] = image_processing.quantize_object_color(cand.rgb_mean, washer_matrix);
                [is_m, min_idx] = ismember(q_color, washer_matrix, 'rows');
                if is_m
                    c_name = w_names{min_idx};
                else
                    c_name = 'unknown';
                end

                % Qualify area and color distance
                area_ok = (cand.area >= area_min) && (cand.area <= area_max);
                color_ok = (color_dist <= color_threshold) && ~strcmp(c_name, 'unknown');

                if ~area_ok || ~color_ok
                    reasons = {};
                    if ~area_ok
                        reasons{end + 1} = sprintf('area %.1f outside [%.1f, %.1f]', ...
                            cand.area, area_min, area_max); %#ok<AGROW>
                    end
                    if ~color_ok
                        reasons{end + 1} = sprintf('color L1 distance %.1f > threshold %.1f (nearest: %s)', ...
                            color_dist, color_threshold, c_name); %#ok<AGROW>
                    end
                    reason_str = strjoin(reasons, '; ');

                    if ~quiet_mode
                        fprintf('[WARNING] Detected object at (%.1f, %.1f) does not qualify as a washer (%s). Ignoring.\n', ...
                            cand.x, cand.y, reason_str);
                    end

                    rej_entry = struct( ...
                        'area', cand.area, ...
                        'x', cand.x, ...
                        'y', cand.y, ...
                        'bbox', cand.bbox, ...
                        'pixel_idx', cand.pixel_idx, ...
                        'rgb_mean', cand.rgb_mean, ...
                        'color_name', c_name, ...
                        'quantized_rgb', q_color, ...
                        'color_distance', color_dist, ...
                        'reason', reason_str);
                    rejected_objects(end + 1) = rej_entry; %#ok<AGROW>
                    continue;
                end

                % Valid washer: calculate angle relative to horizontal reference axis
                ang = image_processing.calculate_angle(ref_point_2, ref_point_1, [cand.x, cand.y]);
                if ang < 0
                    ang = ang + 360;
                end
                snapped_ang = mod(round(ang / 60) * 60, 360);

                val_entry = struct( ...
                    'area', cand.area, ...
                    'x', cand.x, ...
                    'y', cand.y, ...
                    'bbox', cand.bbox, ...
                    'pixel_idx', cand.pixel_idx, ...
                    'rgb_mean', cand.rgb_mean, ...
                    'color_name', c_name, ...
                    'quantized_rgb', q_color, ...
                    'color_distance', color_dist, ...
                    'angle', ang, ...
                    'snapped_angle', snapped_ang);
                valid_washers(end + 1) = val_entry; %#ok<AGROW>
            end

            % Map valid washers to nearest 60° slots.
            num_valid = numel(valid_washers);
            for k = 1:num_valid
                [~, slot_idx] = min(abs(obj.angles - valid_washers(k).snapped_angle));
                slot_colors{slot_idx} = valid_washers(k).color_name;
            end

            if num_valid >= 6 || num_valid > max_washers
                error('VisionSystem:TooManyWashers', ...
                    ['Board read failed. Detected %d washers on the 6-position board ' ...
                    '(maximum allowed is %d, at least one empty space is required to solve). ' ...
                    '%d raw detections, %d rejected. Expected layout unavailable. ' ...
                    'Qualification requires area %.1f to %.1f and color L1 distance at most %.1f. ' ...
                    'Observed snapped slots: %s. %s'], ...
                    num_valid, min(max_washers,5), numel(raw_objects), numel(rejected_objects), ...
                    area_min, area_max, color_threshold, ...
                    VisionSystem.describe_layout(slot_colors,obj.angles), ...
                    VisionSystem.describe_detections(valid_washers));
            end

            % Update GameState
            if ~isempty(obj.game_state)
                obj.game_state.images = imgs;
                obj.game_state.detected_objects = valid_washers;
            end
        end

        function measurement = measure_alignment(obj, frame, bg_frame, expected_colors, nominal_offset_deg, initial_acquisition, allow_recovery)
            % MEASURE_ALIGNMENT Uses raw angles, never snapped occupancy, for pose.
            if nargin < 6
                initial_acquisition = false;
            end
            if nargin < 7
                allow_recovery = false;
            end
            [~, washers, ~, ~] = obj.read_board(frame, bg_frame, true);
            measurement = VisionSystem.estimate_alignment(washers, expected_colors, ...
                nominal_offset_deg, obj.config.rotation_alignment, initial_acquisition, allow_recovery);
        end

        function [is_verified, detected_at_zero, slot_colors, valid_washers, mismatch] = verify_slot_at_zero(obj, frame, bg_frame, expected_color, context_label, report_mismatch)
            % VERIFY_SLOT_AT_ZERO Re-reads the board with CV and verifies that the
            % slot at 0° (slot 1) matches expected_color ('empty' after pickup, or
            % the placed washer color after drop). An executor can request the
            % mismatch as data so it can distinguish a miss from a wrong color.
            if nargin < 5 || isempty(context_label)
                context_label = 'CV verification';
            end
            if nargin < 6, report_mismatch = false; end
            mismatch = [];

            expected_clean = lower(strtrim(char(expected_color)));
            try
                [slot_colors, valid_washers, ~, ~] = obj.read_board(frame, bg_frame, true);
            catch cause
                exception = MException(cause.identifier, ...
                    '%s failed. Expected "%s" at reference angle 0.000 degrees. %s', ...
                    context_label, expected_clean, cause.message);
                throwAsCaller(addCause(exception,cause));
            end
            detected_at_zero = lower(strtrim(char(slot_colors{1})));

            is_verified = strcmp(detected_at_zero, expected_clean);
            if ~is_verified
                reference_detections = valid_washers([valid_washers.snapped_angle] == 0);
                detected_angle = NaN;
                if isscalar(reference_detections)
                    detected_angle = reference_detections.angle;
                end
                mismatch = MException('VisionSystem:VerificationFailed', ...
                    ['%s failed at 0 degrees. Slot expected "%s", but CV detected "%s". ' ...
                    'Slot %s. %d snapped to the reference slot. ' ...
                    'Observed snapped slots: %s. %s'], ...
                    context_label, expected_clean, detected_at_zero, ...
                    VisionSystem.describe_angles(detected_angle,'reference',0), ...
                    numel(reference_detections), ...
                    VisionSystem.describe_layout(slot_colors,obj.angles), ...
                    VisionSystem.describe_detections(valid_washers));
                if ~report_mismatch, throw(mismatch); end
            else
                fprintf('[CV VERIFICATION] %s verified at 0°: slot reads "%s" as expected.\n', ...
                    context_label, detected_at_zero);
            end
        end
    end

    methods (Static)
        function description = describe_layout(colors, angles)
            entries = cell(1,numel(colors));
            for k = 1:numel(colors)
                entries{k} = sprintf('%s at %.3f degrees',colors{k},mod(angles(k),360));
            end
            description = strjoin(entries,', ');
        end

        function description = describe_detections(washers, matched_angles, include_snapped_residual)
            use_slot_reference = nargin < 2;
            if nargin < 3
                include_snapped_residual = false;
            end
            if use_slot_reference || isempty(matched_angles)
                matched_angles = nan(1,numel(washers));
            end
            if isempty(washers)
                description = ['Detected angle unavailable, expected angle unavailable for an association, ' ...
                    'signed difference unavailable.'];
                return;
            end
            entries = cell(1,numel(washers));
            for k = 1:numel(washers)
                washer = washers(k);
                color = 'unknown color';
                if isfield(washer,'color_name')
                    color = washer.color_name;
                end
                detected = NaN;
                if isfield(washer,'angle')
                    detected = washer.angle;
                end
                target_label = 'expected';
                target = matched_angles(k);
                has_slot = isfield(washer,'snapped_angle');
                if use_slot_reference && has_slot
                    target_label = 'snapped slot reference';
                    target = washer.snapped_angle;
                end
                entries{k} = sprintf('%s %s',color, ...
                    VisionSystem.describe_angles(detected,target_label,target));
                if ~use_slot_reference && has_slot
                    if include_snapped_residual
                        comparison = VisionSystem.describe_angles(detected,'snapped slot reference',washer.snapped_angle);
                        entries{k} = sprintf('%s (%s)',entries{k},comparison);
                    else
                        entries{k} = sprintf('%s, snapped slot %.3f degrees',entries{k},washer.snapped_angle);
                    end
                end
            end
            description = sprintf('%d qualified detections. %s.',numel(washers),strjoin(entries,'. '));
        end

        function description = describe_angles(detected, target_label, target)
            has_detected = isnumeric(detected) && isreal(detected) && isscalar(detected) && isfinite(detected);
            detected_text = 'unavailable';
            target_text = 'unavailable';
            difference_text = 'unavailable';
            if has_detected
                detected_text = sprintf('%.3f degrees',detected);
            end
            if isfinite(target)
                target_text = sprintf('%.3f degrees',mod(target,360));
                if has_detected
                    difference_text = sprintf('%+.3f degrees',mod(detected-target+180,360)-180);
                end
            end
            description = sprintf('detected angle %s, %s angle %s, signed difference %s', ...
                detected_text,target_label,target_text,difference_text);
        end

        function measurement = estimate_alignment(washers, expected_colors, nominal_offset_deg, settings, initial_acquisition, allow_recovery)
            % ESTIMATE_ALIGNMENT Conservative one-to-one visible board matching.
            % expected_colors is indexed by physical slot. Positive residual
            % means the board is clockwise beyond its nominal orientation.
            % Initial acquisition uses the strict nearest-slot interval;
            % subsequent tracking retains the configured association limit.
            if nargin < 5
                initial_acquisition = false;
            end
            if nargin < 6
                allow_recovery = false;
            end
            measurement = struct('valid',false,'residual_deg',NaN,'max_abs_residual_deg',Inf, ...
                'mean_abs_residual_deg',Inf,'fit_error_deg',NaN,'recovered',false, ...
                'matched_count',0,'reason','','valid_washers',washers,'matched_angles_deg',[]);
            if ~islogical(initial_acquisition) || ~isscalar(initial_acquisition)
                measurement.reason = 'Initial acquisition mode must be a logical scalar.';
                return;
            end
            if ~iscell(expected_colors) || numel(expected_colors) ~= 6 || ...
                    ~isnumeric(nominal_offset_deg) || ~isreal(nominal_offset_deg) || ...
                    ~isscalar(nominal_offset_deg) || ~isfinite(nominal_offset_deg)
                measurement.reason = 'Invalid expected layout or nominal orientation.';
                return;
            end
            expected_colors = reshape(expected_colors,1,[]);
            occupied = find(~strcmp(expected_colors,'empty'));
            if isempty(occupied)
                measurement.reason = 'No visible landmarks remain.';
                return;
            end
            if numel(washers) ~= numel(occupied)
                measurement.reason = 'Missing or unexpected visible washer.';
                return;
            end
            if ~isfield(washers,'angle') || ~isfield(washers,'color_name')
                measurement.reason = 'Invalid washer detection.';
                return;
            end
            for j = 1:numel(washers)
                angle = washers(j).angle;
                if ~isnumeric(angle) || ~isreal(angle) || ~isscalar(angle) || ~isfinite(angle)
                    measurement.reason = 'Invalid washer angle.';
                    return;
                end
            end
            expected_angles = (occupied-1)*60 + nominal_offset_deg;
            deltas = mod([washers.angle]-expected_angles(:)+180,360)-180;
            same_color = false(size(deltas));
            for k = 1:numel(occupied)
                same_color(k,:) = strcmp({washers.color_name},expected_colors{occupied(k)});
            end
            fit_tolerance = settings.tolerance_deg;
            if isfield(settings,'fit_tolerance_deg')
                fit_tolerance = settings.fit_tolerance_deg;
            end
            if initial_acquisition
                matches = same_color & abs(deltas) < 30;
            else
                matches = same_color & abs(deltas) <= settings.association_limit_deg;
            end
            if all(sum(matches,2) == 1) && all(sum(matches,1) == 1)
                [assignment,~] = find(matches.');
                assignment = assignment.';
            elseif initial_acquisition
                measurement.reason = ['Cannot acquire a unique board pose. ' ...
                    'Recalibrate and READ BOARD before execution.'];
                return;
            elseif allow_recovery
                [assignment,measurement.reason] = VisionSystem.recover_assignment( ...
                    deltas,same_color,fit_tolerance);
                if isempty(assignment)
                    return;
                end
                measurement.recovered = true;
            else
                measurement.reason = 'Missing or ambiguous washer association.';
                return;
            end
            matched_angles = nan(1,numel(washers));
            matched_angles(assignment) = expected_angles;
            measurement.matched_angles_deg = matched_angles;
            residuals = deltas(sub2ind(size(deltas),1:numel(occupied),assignment));
            [residual,deviations] = VisionSystem.alignment_fit(residuals);
            measurement.fit_error_deg = mean(deviations);
            if (initial_acquisition && any(deviations > settings.tolerance_deg)) || ...
                    (~initial_acquisition && measurement.fit_error_deg > fit_tolerance)
                measurement.reason = 'Visible washers disagree on board orientation.';
                return;
            end
            measurement.valid = true;
            measurement.residual_deg = residual;
            measurement.max_abs_residual_deg = max(abs(residuals));
            measurement.mean_abs_residual_deg = mean(abs(residuals));
            measurement.matched_count = numel(residuals);
            measurement.reason = 'Board orientation measured.';
        end
    end

    methods (Static, Access = private)
        function [assignment,reason] = recover_assignment(deltas,same_color,fit_tolerance)
            % Enumerate the complete assignments on the six-slot board.
            % Check uniqueness before applying the recovery range so a
            % rotationally symmetric layout cannot alias to a nearby pose.
            assignment = [];
            reason = 'No consistent washer association for shared-offset recovery.';
            slots = 1:size(deltas,1);
            candidates = perms(slots);
            for k = 1:size(candidates,1)
                indices = sub2ind(size(deltas),slots,candidates(k,:));
                if ~all(same_color(indices))
                    continue;
                end
                [~,deviations] = VisionSystem.alignment_fit(deltas(indices));
                if mean(deviations) > fit_tolerance
                    continue;
                end
                if ~isempty(assignment)
                    assignment = [];
                    reason = 'Multiple board orientations fit shared-offset recovery.';
                    return;
                end
                assignment = candidates(k,:);
            end
            if ~isempty(assignment) && any(abs(deltas(sub2ind(size(deltas),slots,assignment))) >= 30)
                assignment = [];
                reason = 'Shared-offset recovery requires all matched differences to be less than 30 degrees.';
            end
        end

        function [residual,deviations] = alignment_fit(residuals)
            residual = atan2d(mean(sind(residuals)),mean(cosd(residuals)));
            deviations = abs(mod(residuals-residual+180,360)-180);
        end
    end
end
