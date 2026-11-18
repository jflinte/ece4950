classdef BoardController < handle
    % BOARDCONTROLLER Modular hardware control and simulation turntable engine.
    %
    % Provides external hardware control methods:
    %   - rotate_board(angle_deg)
    %   - activate_magnet(state)
    %   - move_arm(position)
    %
    % Live commands require a running, connected external-mode model.
    % In simulation mode, commands dynamically update the simulated
    % board state (rotating slots, picking up washers at 0°, and dropping washers at 0°).

    properties
        is_simulation = true
        cam = []
        game_state = []
        config = []

        % World-indexed board slots at [0°, 60°, 120°, 180°, 240°, 300°]
        % Slot 1 is always world angle 0° (the physical pickup/drop-off station)
        world_slots = {'empty', 'yellow', 'black', 'red', 'blue', 'green'}
        angles = [0, 60, 120, 180, 240, 300]

        % Cumulative board rotation in degrees
        cumulative_rotation = 0
        simulation_rotation_residual_deg = 0

        % Arm and magnet physical/simulated state at 0°
        arm_position = 'up'     % 'up', 'down', or an intermediate numeric angle
        is_magnet_on = false    % true ('on') or false ('off')
        held_washer = 'empty'   % washer color currently held by the magnet arm

        % Cached empty background image
        background_frame = []

        % Synthetic noise blobs for testing non-qualifying object warnings
        injected_blobs = struct('x', {}, 'y', {}, 'radius', {}, 'rgb', {})

        % Command history log for verification and testing
        command_log = {}
        actuator = []
        arm_angle_deg = 10
    end

    properties (Access = private)
        command_in_progress = false
    end

    methods
        function obj = BoardController(game_state, config_mgr, cam_input, actuator, reset_rotation_on_startup)
            % BOARDCONTROLLER Initializes hardware camera or simulation turntable.
            % The optional startup reset commands an absolute zero target in live mode.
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

            if ~isempty(obj.config.board_geometry) && isfield(obj.config.board_geometry, 'angles')
                obj.angles = obj.config.board_geometry.angles;
            end

            obj.is_simulation = logical(obj.config.simulation);
            if nargin >= 4 && ~isempty(actuator)
                obj.actuator = actuator;
            else
                obj.actuator = SimulinkActuator();
            end

            % Handle optional camera override
            if nargin >= 3 && ~isempty(cam_input)
                if ischar(cam_input) || isstring(cam_input)
                    mode_str = strtrim(char(cam_input));
                    if any(strcmpi(mode_str, {'synthetic', 'simulation', '--simulation', 'mock'}))
                        obj.is_simulation = true;
                    elseif any(strcmpi(mode_str, {'hardware', 'live', '--hardware', 'camera', 'main'}))
                        obj.is_simulation = false;
                        obj.try_connect_camera('');
                    elseif ~exist(mode_str, 'file')
                        obj.is_simulation = false;
                        obj.try_connect_camera(mode_str);
                    end
                elseif isobject(cam_input) || isstruct(cam_input)
                    obj.cam = cam_input;
                    obj.is_simulation = false;
                end
            elseif ~obj.is_simulation
                obj.try_connect_camera('');
            end

            % Initialize simulation board with random default washer placement
            if obj.is_simulation
                obj.randomize_board();
            else
                obj.move_arm('up');
                if nargin >= 5 && reset_rotation_on_startup
                    delay_ms = obj.command_delay('rotate_board');
                    obj.execute_live('reset_board_rotation', 0, 'Constant1', 0, delay_ms);
                end
            end

            % Generate or capture initial background frame
            obj.background_frame = obj.capture_background_frame();
            BoardController.active_instance(obj);
        end

        function try_connect_camera(obj, cam_name)
            % TRY_CONNECT_CAMERA Attempts camera capture independently of actuation.
            try
                if ~isempty(cam_name)
                    obj.cam = webcam(char(cam_name));
                else
                    try
                        obj.cam = webcam('Brio 100');
                    catch
                        obj.cam = webcam();
                    end
                end
                obj.is_simulation = false;
            catch ME
                fprintf('[HARDWARE] Could not connect to webcam (%s). Using synthetic camera frames.\n', ME.message);
                obj.cam = [];
            end
        end

        function randomize_board(obj)
            % RANDOMIZE_BOARD Places the default washers (red, black, yellow, green, blue, empty)
            % in a random configuration on the simulated board.
            pool = {'red', 'black', 'yellow', 'green', 'blue', 'empty'};
            if ~isempty(obj.game_state) && ~isempty(obj.game_state.default_color_pool) && ...
               numel(obj.game_state.default_color_pool) == 6
                pool = reshape(obj.game_state.default_color_pool, 1, 6);
            end
            perm_idx = randperm(6);
            obj.world_slots = pool(perm_idx);
            obj.cumulative_rotation = 0;
            obj.simulation_rotation_residual_deg = 0;
            obj.held_washer = 'empty';
            obj.is_magnet_on = false;
            obj.arm_position = 'up';
            obj.arm_angle_deg = obj.config.arm_thresholds.up_deg;
        end

        function set_board_colors(obj, color_list)
            % SET_BOARD_COLORS Explicitly sets the 6 world slot colors in simulation mode.
            assert(iscell(color_list) && numel(color_list) == 6, ...
                'color_list must be a 6-element cell array.');
            clean_slots = cell(1, 6);
            for k = 1:6
                [c_name, ~] = GameState.parse_pair(color_list{k}, obj.angles(k));
                clean_slots{k} = c_name;
            end
            obj.world_slots = clean_slots;
            obj.cumulative_rotation = 0;
            obj.simulation_rotation_residual_deg = 0;
            obj.held_washer = 'empty';
        end

        function rotate_board(obj, angle_deg)
            if ~isa(obj, 'BoardController')
                [obj, angle_deg] = deal(angle_deg, obj);
            end
            % Relative input becomes an unwrapped absolute live model target.
            validateattributes(angle_deg, {'numeric'}, {'real','finite','scalar'}, 'rotate_board','angle_deg');
            angle_deg = double(angle_deg);
            delay_ms = obj.command_delay('rotate_board');
            if ~obj.is_simulation
                try
                    obj.actuator.assert_ready();
                    current = obj.actuator.read_parameter('Constant1');
                    validateattributes(current, {'numeric'}, {'real','finite','scalar'});
                    target = double(current) - angle_deg;
                    validateattributes(target, {'numeric'}, {'real','finite','scalar'});
                catch ME
                    obj.hardware_error('rotate_board', 'Constant1', ME);
                end
                obj.execute_live('rotate_board', angle_deg, 'Constant1', target, delay_ms);
            else
                obj.simulation_command('rotate_board', angle_deg, delay_ms);
                total = obj.simulation_rotation_residual_deg + angle_deg;
                slot_shift = round(total / 60);
                obj.world_slots = circshift(obj.world_slots, slot_shift);
                obj.simulation_rotation_residual_deg = total - slot_shift * 60;
            end
            obj.cumulative_rotation = mod(obj.cumulative_rotation + angle_deg, 360);
        end

        function activate_magnet(obj, state)
            if ~isa(obj, 'BoardController')
                [obj, state] = deal(state, obj);
            end
            % ACTIVATE_MAGNET Turns the electromagnet 'on' or 'off' at 0°.
            if (islogical(state) || isnumeric(state)) && isreal(state) && ...
                    isscalar(state) && isfinite(state) && any(state == [0 1])
                is_on = logical(state);
            elseif (ischar(state) && isrow(state)) || (isstring(state) && isscalar(state))
                state_str = lower(strtrim(char(state)));
                if any(strcmp(state_str, {'on','true','1','activate'}))
                    is_on = true;
                elseif any(strcmp(state_str, {'off','false','0','deactivate'}))
                    is_on = false;
                else
                    error('BoardController:InvalidMagnetState', 'Magnet state must be on/off or scalar 0/1.');
                end
            else
                error('BoardController:InvalidMagnetState', 'Magnet state must be on/off or scalar 0/1.');
            end

            state_label = 'off';
            if is_on
                state_label = 'on';
            end

            delay_ms = obj.command_delay('activate_magnet');
            if obj.is_simulation
                obj.simulation_command('activate_magnet', state_label, delay_ms);
            else
                obj.execute_live('activate_magnet', state_label, 'MagnetCommand', uint8(is_on), delay_ms);
            end

            prev_magnet = obj.is_magnet_on;
            obj.is_magnet_on = is_on;

            if obj.is_simulation
                % If arm is currently down at 0° (slot 1):
                aligned = abs(obj.simulation_rotation_residual_deg) <= obj.config.rotation_alignment.tolerance_deg;
                if isequal(obj.arm_position, 'down') && aligned
                    if is_on && ~prev_magnet
                        % Engage washer at 0° (slot 1)
                        if strcmp(obj.held_washer, 'empty') && ~strcmp(obj.world_slots{1}, 'empty')
                            obj.held_washer = obj.world_slots{1};
                            obj.world_slots{1} = 'empty';
                        end
                    elseif ~is_on && prev_magnet
                        % Release held washer into 0° (slot 1)
                        if ~strcmp(obj.held_washer, 'empty')
                            obj.world_slots{1} = obj.held_washer;
                            obj.held_washer = 'empty';
                        end
                    end
                elseif ~is_on && ~strcmp(obj.held_washer, 'empty') && aligned
                    % If magnet deactivated while holding a washer, it drops to 0° (slot 1)
                    obj.world_slots{1} = obj.held_washer;
                    obj.held_washer = 'empty';
                end
            end
        end

        function move_arm(obj, position)
            if ~isa(obj, 'BoardController')
                [obj, position] = deal(position, obj);
            end
            % Numeric input is absolute degrees; omitted input means up.
            if nargin < 2, position = 'up'; end
            thresholds = obj.config.arm_thresholds;
            validateattributes(thresholds.up_deg, {'numeric'}, {'real','finite','scalar','>=',0,'<=',180});
            validateattributes(thresholds.down_deg, {'numeric'}, {'real','finite','scalar','>=',0,'<=',180});
            if thresholds.up_deg == thresholds.down_deg
                error('BoardController:InvalidArmThresholds', 'Arm up and down angles must differ.');
            end
            if isnumeric(position)
                validateattributes(position, {'numeric'}, {'real','finite','scalar','>=',0,'<=',180}, 'move_arm','position');
                target = double(position); value = target;
            elseif (ischar(position) && isrow(position)) || (isstring(position) && isscalar(position))
                value = lower(strtrim(char(position)));
                if strcmp(value,'up')
                    target = thresholds.up_deg;
                elseif strcmp(value,'down')
                    target = thresholds.down_deg;
                else
                    error('BoardController:InvalidArmPosition', 'Arm position must be up/down or an angle from 0 to 180 degrees.');
                end
            else
                error('BoardController:InvalidArmPosition', 'Arm position must be up/down or an angle from 0 to 180 degrees.');
            end
            if target == thresholds.up_deg
                position_state = 'up';
            elseif target == thresholds.down_deg
                position_state = 'down';
            else
                position_state = target;
            end
            delay_ms = obj.command_delay('move_arm');
            if obj.is_simulation
                obj.simulation_command('move_arm', value, delay_ms);
            else
                obj.execute_live('move_arm', value, 'Constant2', target, delay_ms);
            end
            obj.arm_position = position_state;
            obj.arm_angle_deg = target;
            if obj.is_simulation && isequal(position_state,'down') && obj.is_magnet_on && ...
                    abs(obj.simulation_rotation_residual_deg) <= obj.config.rotation_alignment.tolerance_deg
                if strcmp(obj.held_washer,'empty') && ~strcmp(obj.world_slots{1},'empty')
                    obj.held_washer = obj.world_slots{1};
                    obj.world_slots{1} = 'empty';
                end
            end
        end

        function bg = capture_background_frame(obj, strict)
            % CAPTURE_BACKGROUND_FRAME Captures or renders the empty board background image.
            % Explicit operator captures must not disguise a camera failure as simulation.
            if nargin < 2, strict = false; end
            if ~obj.is_simulation && ~isempty(obj.cam)
                try
                    if isobject(obj.cam)
                        bg = snapshot(obj.cam);
                        return;
                    elseif isstruct(obj.cam) && isfield(obj.cam, 'snapshot')
                        bg = obj.cam.snapshot();
                        return;
                    end
                catch ME
                    if strict, rethrow(ME); end
                end
            end
            if strict && ~obj.is_simulation
                error('BoardController:BackgroundCaptureUnavailable', ...
                    'No supported camera is available for background capture.');
            end
            bg = obj.render_synthetic_board('background', {});
        end

        function frame = get_frame(obj, strict)
            % GET_FRAME Returns the current camera snapshot or simulated board image.
            % Strict execution captures must never substitute a synthetic frame.
            if nargin < 2, strict = false; end
            if ~obj.is_simulation && ~isempty(obj.cam)
                try
                    if isobject(obj.cam)
                        frame = snapshot(obj.cam);
                        return;
                    elseif isstruct(obj.cam) && isfield(obj.cam, 'snapshot')
                        frame = obj.cam.snapshot();
                        return;
                    end
                catch ME
                    if strict
                        error('BoardController:CameraCaptureFailed', ...
                            'Camera capture failed: %s', ME.message);
                    end
                end
            end
            if strict && ~obj.is_simulation
                error('BoardController:CameraUnavailable', 'No usable live camera is available.');
            end
            frame = obj.render_synthetic_board('live', obj.world_slots);
        end

        function frame = render_synthetic_board(obj, mode, washer_color_list)
            % RENDER_SYNTHETIC_BOARD Renders a 640x480 RGB image of the 6-slot turntable board
            % using canonical washer colors from GameState.
            geom = obj.config.board_geometry;
            W = geom.image_width;
            H = geom.image_height;
            R = geom.board_radius;
            r_pos = geom.slot_radius;
            washer_r = geom.washer_radius;
            inner_hole_r = geom.inner_hole_radius;

            frame = uint8(220 * ones(H, W, 3));

            b_cx = W / 2;
            b_cy = H / 2;
            [xx, yy] = meshgrid(1:W, 1:H);
            dist_sq = (xx - b_cx).^2 + (yy - b_cy).^2;
            board_mask = dist_sq <= R^2;
            border_mask = dist_sq <= R^2 & dist_sq >= (R - 3)^2;

            for c = 1:3
                slice = frame(:, :, c);
                slice(board_mask) = 205;
                slice(border_mask) = 90;
                frame(:, :, c) = slice;
            end

            if strcmpi(mode, 'background')
                return;
            end

            if nargin < 3 || isempty(washer_color_list)
                washer_color_list = obj.world_slots;
            end

            % Obtain single-source-of-truth color map from GameState
            if ~isempty(obj.game_state) && ~isempty(obj.game_state.color_map)
                washer_rgb_map = obj.game_state.color_map;
            else
                washer_rgb_map = obj.config.get_color_map();
            end

            for k = 1:min(length(washer_color_list), 6)
                c_name = lower(strtrim(char(washer_color_list{k})));
                if strcmp(c_name, 'empty') || strcmpi(c_name, 'Not Read') || ~isKey(washer_rgb_map, c_name)
                    continue;
                end

                w_rgb = washer_rgb_map(c_name);
                ang = obj.angles(k) - obj.config.board_geometry.reference_axis_deg + ...
                    obj.simulation_rotation_residual_deg;
                wx = b_cx + r_pos * cosd(ang);
                wy = b_cy + r_pos * sind(ang);

                w_dist_sq = (xx - wx).^2 + (yy - wy).^2;
                w_mask = w_dist_sq <= washer_r^2;
                hole_mask = w_dist_sq <= inner_hole_r^2;
                border_w = w_dist_sq <= washer_r^2 & w_dist_sq >= (washer_r - 2)^2;

                for c = 1:3
                    slice = frame(:, :, c);
                    slice(w_mask) = w_rgb(c);
                    slice(hole_mask) = 205;
                    slice(border_w) = max(0, w_rgb(c) - 40);
                    frame(:, :, c) = slice;
                end
            end

            % Render any injected test/noise blobs
            for b = 1:numel(obj.injected_blobs)
                blob = obj.injected_blobs(b);
                b_dist_sq = (xx - blob.x).^2 + (yy - blob.y).^2;
                b_mask = b_dist_sq <= blob.radius^2;
                for c = 1:3
                    slice = frame(:, :, c);
                    slice(b_mask) = blob.rgb(c);
                    frame(:, :, c) = slice;
                end
            end
        end
    end

    methods (Access = private)
        function delay_ms = command_delay(obj, action)
            delay_ms = 0;
            if obj.is_simulation
                timing = obj.config.simulation_timing;
            %elseif strcmp(action, 'activate_magnet')
                %return;
            else
                timing = obj.config.hardware_timing;
            end
            delay_ms = timing.([action '_ms']);
            validateattributes(delay_ms, {'numeric'}, {'real','finite','scalar','nonnegative'});
        end

        function simulation_command(obj, action, value, delay_ms)
            obj.print_command(action, value, delay_ms);
            if delay_ms > 0, pause(delay_ms / 1000); end
            obj.command_log{end + 1} = struct('action',action,'value',value,'duration_ms',delay_ms);
        end

        function execute_live(obj, action, value, block, target, delay_ms)
            if obj.command_in_progress
                error('BoardController:CommandInProgress', ...
                    'Cannot issue %s while another actuator command is settling.', action);
            end
            obj.command_in_progress = true;
            release_command = onCleanup(@() obj.finish_command());
            entry = struct('action',action,'value',value,'duration_ms',delay_ms, ...
                'block',block,'target',target,'write_issued',true,'completed',false,'error','');
            try
                obj.actuator.assert_ready();
                obj.actuator.write_parameter(block, target);
            catch ME
                obj.hardware_error(action, block, ME);
            end
            % An issued write remains visible even if settling fails.
            idx = numel(obj.command_log) + 1;
            obj.command_log{idx} = entry;
            try
                if delay_ms > 0, obj.actuator.wait(delay_ms / 1000); end
                obj.actuator.assert_ready();
            catch ME
                obj.command_log{idx}.error = ME.message;
                obj.hardware_error(action, block, ME);
            end
            obj.command_log{idx}.completed = true;
            obj.print_command(action, value, delay_ms);
        end

        function finish_command(obj)
            obj.command_in_progress = false;
        end

        function print_command(~, action, value, delay_ms)
            if isnumeric(value), value = sprintf('%.17g',value); end
            fprintf('[HARDWARE] %s(%s) [%g ms]\n',action,value,delay_ms);
        end

        function hardware_error(~, action, block, cause)
            failure = MException('BoardController:HardwareCommandFailed', ...
                '%s failed at %s: %s', action, block, cause.message);
            failure = addCause(failure, cause);
            throwAsCaller(failure);
        end
    end

    methods (Static)
        function inst = active_instance(new_inst)
            % ACTIVE_INSTANCE Stores or retrieves the active BoardController singleton
            % so standalone rotate_board / activate_magnet / move_arm functions can delegate.
            persistent current_inst;
            if nargin >= 1
                current_inst = new_inst;
            end
            inst = current_inst;
        end
    end
end
