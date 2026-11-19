classdef ConfigManager < handle
    % CONFIGMANAGER Loads, validates, and manages JSON configuration for the
    % ECE 4950 Washer Sorting Application.
    %
    % Provides the single source of truth for:
    %   - Execution mode (simulation vs. live hardware video stream)
    %   - Canonical washer color RGB triplets:
    %       red:    [160, 50, 35]
    %       green:  [100, 150, 140]
    %       blue:   [30, 50, 110]
    %       yellow: [190, 160, 80]
    %       black:  [15, 15, 15]
    %   - Washer qualification thresholds (area_min, area_max, color_threshold, max_washers)
    %   - Computer vision pipeline parameters (diff_threshold, smooth_width, morph_shape, iou_threshold)
    %   - Solver parameters and synthetic board geometry

    properties
        config_file = 'configs/app/config_simulation.json'
        execution_mode = 'simulation'
        simulation = true

        canonical_colors = struct( ...
            'red',    [160,  50,  35], ...
            'green',  [100, 150, 140], ...
            'blue',   [ 50,  100, 140], ...
            'yellow', [190, 160,  80], ...
            'black',  [ 15,  15,  15])

        color_order = {'red', 'green', 'blue', 'yellow', 'black'}
        default_color_pool = {'red', 'green', 'blue', 'yellow', 'black', 'empty'}

        washer_qualification = struct( ...
            'area_min', 3000, ...
            'area_max', 6000, ...
            'color_threshold', 60, ...
            'max_washers', 5)

        cv_pipeline = struct( ...
            'diff_threshold', 40, ...
            'smooth_width', 10, ...
            'morph_shape', 'disk', ...
            'iou_threshold', 0.25)

        solver = struct( ...
            'magnet_cost_per_activation', 2, ...
            'verbosity', 'HIGH')

        simulation_timing = struct( ...
            'rotate_board_ms', 300, ...
            'move_arm_ms', 300, ...
            'activate_magnet_ms', 10)

        arm_thresholds = struct('up_deg', 10, 'down_deg', 98)

        hardware_timing = struct( ...
            'rotate_board_ms', 300, ...
            'move_arm_ms', 300, ...
            'activate_magnet_ms', 300)

        rotation_alignment = struct( ...
            'tolerance_deg', 2, ...
            'association_limit_deg', 20, ...
            'max_corrections', 3, ...
            'max_correction_deg', 10, ...
            'learning_rate', 0.2, ...
            'compensation_bound_deg', 10, ...
            'positive_bias_deg', 0, ...
            'negative_bias_deg', 0)

        execution_retries = struct('pickup_retries', 2, 'vision_rechecks', 3)

        board_geometry = struct( ...
            'angles', [0, 60, 120, 180, 240, 300], ...
            'reference_axis_deg', 120, ...
            'image_width', 640, ...
            'image_height', 480, ...
            'board_radius', 185, ...
            'slot_radius', 110, ...
            'washer_radius', 40, ...
            'inner_hole_radius', 14)

        app_ui = struct('enable_background_capture', true, 'enable_reference_drag', true, ...
            'enable_arm_toggle', false, 'enable_alignment_vector', false)

        raw_data = struct()
    end

    methods
        function obj = ConfigManager(config_input)
            % CONFIGMANAGER Construct a ConfigManager from a JSON path, struct, or mode flag.
            if nargin < 1 || isempty(config_input)
                config_input = ConfigManager.default_config_path();
            end
            obj.apply_input(config_input);
        end

        function apply_input(obj, config_input)
            % APPLY_INPUT Parses JSON file path, struct, or mode string.
            if isa(config_input, 'ConfigManager')
                obj.merge_struct(struct('app_ui', config_input.app_ui, ...
                    'arm_thresholds', config_input.arm_thresholds, ...
                    'rotation_alignment', config_input.rotation_alignment, ...
                    'execution_retries', config_input.execution_retries, ...
                    'hardware_timing', config_input.hardware_timing));
                obj.config_file = config_input.config_file;
                obj.execution_mode = config_input.execution_mode;
                obj.simulation = config_input.simulation;
                obj.canonical_colors = config_input.canonical_colors;
                obj.color_order = config_input.color_order;
                obj.default_color_pool = config_input.default_color_pool;
                obj.washer_qualification = config_input.washer_qualification;
                obj.cv_pipeline = config_input.cv_pipeline;
                obj.solver = config_input.solver;
                obj.simulation_timing = config_input.simulation_timing;
                obj.board_geometry = config_input.board_geometry;
                obj.raw_data = config_input.raw_data;
                return;
            end

            if ischar(config_input) || isstring(config_input)
                str_in = strtrim(char(config_input));
                if any(strcmpi(str_in, {'synthetic', 'simulation', '--simulation', 'mock'}))
                    def_path = ConfigManager.default_config_path();
                    if ~isempty(def_path)
                        obj.load_from_file(def_path);
                    end
                    obj.simulation = true;
                    obj.execution_mode = 'simulation';
                    return;
                elseif any(strcmpi(str_in, {'hardware', 'live', '--hardware', 'camera', 'main'}))
                    hw_path = ConfigManager.resolve_config_path('config_main.json');
                    if isempty(hw_path)
                        hw_path = ConfigManager.default_config_path();
                    end
                    if ~isempty(hw_path)
                        obj.load_from_file(hw_path);
                    end
                    obj.simulation = false;
                    obj.execution_mode = 'hardware';
                    return;
                else
                    resolved_path = ConfigManager.resolve_config_path(str_in);
                    if ~isempty(resolved_path)
                        obj.load_from_file(resolved_path);
                        return;
                    else
                        error('ConfigManager:FileNotFound', ...
                            'Configuration file "%s" not found.', str_in);
                    end
                end
            elseif isstruct(config_input)
                obj.config_file = 'in-memory-struct';
                obj.merge_struct(config_input);
            end
        end

        function load_from_file(obj, filepath)
            % LOAD_FROM_FILE Reads and decodes a JSON configuration file.
            resolved = ConfigManager.resolve_config_path(filepath);
            if isempty(resolved)
                error('ConfigManager:FileNotFound', ...
                    'Configuration file "%s" not found.', filepath);
            end
            obj.config_file = char(resolved);
            raw_text = fileread(resolved);
            data = jsondecode(raw_text);
            obj.raw_data = data;
            obj.merge_struct(data);
        end

        function merge_struct(obj, data)
            % MERGE_STRUCT Applies decoded JSON struct fields over defaults.
            alignment = obj.rotation_alignment;
            if isfield(data, 'rotation_alignment')
                alignment = ConfigManager.validate_rotation_alignment(data.rotation_alignment, alignment);
            end
            retries = obj.execution_retries;
            if isfield(data, 'execution_retries')
                source = data.execution_retries;
                if ~isstruct(source) || ~isscalar(source)
                    error('ConfigManager:InvalidExecutionRetries', ...
                        'execution_retries must be a scalar object.');
                end
                for field = fieldnames(retries)'
                    name = field{1};
                    if ~isfield(source, name), continue; end
                    count = source.(name);
                    if ~isnumeric(count) || ~isreal(count) || ~isscalar(count) || ...
                            ~isfinite(count) || count < 0 || count ~= fix(count)
                        error('ConfigManager:InvalidExecutionRetries', ...
                            'execution_retries.%s must be a finite nonnegative integer.', name);
                    end
                    retries.(name) = double(count);
                end
            end
            ui = obj.app_ui;
            if isfield(data, 'app_ui')
                source_ui = data.app_ui;
                if ~isstruct(source_ui) || ~isscalar(source_ui)
                    error('ConfigManager:InvalidAppUI', 'app_ui must be a scalar object.');
                end
                for field = {'enable_background_capture', 'enable_reference_drag', ...
                        'enable_arm_toggle', 'enable_alignment_vector'}
                    key = field{1};
                    if isfield(source_ui, key)
                        value = source_ui.(key);
                        if ~islogical(value) || ~isscalar(value)
                            error('ConfigManager:InvalidAppUI', 'app_ui.%s must be a boolean.', key);
                        end
                        ui.(key) = value;
                    end
                end
            end
            % Validate before applying either hardware group, including on copies.
            arms = obj.arm_thresholds;
            if isfield(data, 'arm_thresholds')
                source = data.arm_thresholds;
                if ~isstruct(source) || ~isscalar(source)
                    error('ConfigManager:InvalidArmThresholds', ...
                        'arm_thresholds must be a scalar struct with up_deg and down_deg.');
                end
                for field = {'up_deg', 'down_deg'}
                    if isfield(source, field{1})
                        arms.(field{1}) = source.(field{1});
                    end
                end
            end
            for field = {'up_deg', 'down_deg'}
                value = arms.(field{1});
                if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ...
                        ~isfinite(value) || value < 0 || value > 180
                    error('ConfigManager:InvalidArmThresholds', ...
                        'arm_thresholds.%s must be a finite real scalar in [0, 180] degrees.', field{1});
                end
                arms.(field{1}) = double(value);
            end
            if arms.up_deg == arms.down_deg
                error('ConfigManager:InvalidArmThresholds', ...
                    'arm_thresholds.up_deg and down_deg must be distinct.');
            end

            timing = obj.hardware_timing;
            timing_fields = {'rotate_board_ms', 'move_arm_ms', 'activate_magnet_ms'};
            if isfield(data, 'hardware_timing')
                source = data.hardware_timing;
                if ~isstruct(source) || ~isscalar(source)
                    error('ConfigManager:InvalidHardwareTiming', ...
                        'hardware_timing must be a scalar struct with actuator delays in milliseconds.');
                end
                for field = timing_fields
                    if isfield(source, field{1})
                        timing.(field{1}) = source.(field{1});
                    end
                end
            end
            for field = timing_fields
                value = timing.(field{1});
                if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ...
                        ~isfinite(value) || value < 0
                    error('ConfigManager:InvalidHardwareTiming', ...
                        'hardware_timing.%s must be a nonnegative finite real scalar in milliseconds.', field{1});
                end
                timing.(field{1}) = double(value);
            end
            obj.arm_thresholds = arms;
            obj.hardware_timing = timing;
            obj.rotation_alignment = alignment;

            if isfield(data, 'simulation')
                obj.simulation = logical(data.simulation);
                if obj.simulation
                    obj.execution_mode = 'simulation';
                else
                    obj.execution_mode = 'hardware';
                end
            end

            if isfield(data, 'execution_mode') && ~isempty(data.execution_mode)
                obj.execution_mode = lower(strtrim(char(data.execution_mode)));
                if ~isfield(data, 'simulation')
                    obj.simulation = any(strcmpi(obj.execution_mode, {'simulation', 'synthetic', 'mock'}));
                end
            end

            if isfield(data, 'color_order') && ~isempty(data.color_order)
                co = data.color_order;
                if isstring(co) || ischar(co)
                    co = cellstr(co);
                end
                obj.color_order = reshape(lower(strtrim(co)), 1, []);
            end

            if isfield(data, 'canonical_colors') && isstruct(data.canonical_colors)
                fn = fieldnames(data.canonical_colors);
                for i = 1:numel(fn)
                    c_name = lower(strtrim(fn{i}));
                    rgb_val = reshape(double(data.canonical_colors.(fn{i})), 1, 3);
                    obj.canonical_colors.(c_name) = rgb_val;
                    if ~any(strcmpi(obj.color_order, c_name))
                        obj.color_order{end + 1} = c_name;
                    end
                end
            end

            if isfield(data, 'default_color_pool') && ~isempty(data.default_color_pool)
                dp = data.default_color_pool;
                if isstring(dp) || ischar(dp)
                    dp = cellstr(dp);
                end
                obj.default_color_pool = reshape(lower(strtrim(dp)), 1, []);
            else
                obj.default_color_pool = [obj.color_order, {'empty'}];
            end

            if isfield(data, 'washer_qualification') && isstruct(data.washer_qualification)
                wq = data.washer_qualification;
                if isfield(wq, 'area_min'), obj.washer_qualification.area_min = double(wq.area_min); end
                if isfield(wq, 'area_max'), obj.washer_qualification.area_max = double(wq.area_max); end
                if isfield(wq, 'color_threshold'), obj.washer_qualification.color_threshold = double(wq.color_threshold); end
                if isfield(wq, 'max_washers'), obj.washer_qualification.max_washers = double(wq.max_washers); end
            end

            if isfield(data, 'cv_pipeline') && isstruct(data.cv_pipeline)
                cv = data.cv_pipeline;
                if isfield(cv, 'diff_threshold'), obj.cv_pipeline.diff_threshold = double(cv.diff_threshold); end
                if isfield(cv, 'smooth_width'), obj.cv_pipeline.smooth_width = double(cv.smooth_width); end
                if isfield(cv, 'morph_shape'), obj.cv_pipeline.morph_shape = char(cv.morph_shape); end
                if isfield(cv, 'iou_threshold'), obj.cv_pipeline.iou_threshold = double(cv.iou_threshold); end
            end

            if isfield(data, 'solver') && isstruct(data.solver)
                slv = data.solver;
                if isfield(slv, 'magnet_cost_per_activation')
                    obj.solver.magnet_cost_per_activation = double(slv.magnet_cost_per_activation);
                end
                if isfield(slv, 'verbosity')
                    obj.solver.verbosity = upper(strtrim(char(slv.verbosity)));
                end
            end

            if isfield(data, 'simulation_timing') && isstruct(data.simulation_timing)
                st = data.simulation_timing;
                if isfield(st, 'rotate_board_ms')
                    obj.simulation_timing.rotate_board_ms = double(st.rotate_board_ms);
                end
                if isfield(st, 'move_arm_ms')
                    obj.simulation_timing.move_arm_ms = double(st.move_arm_ms);
                end
                if isfield(st, 'activate_magnet_ms')
                    obj.simulation_timing.activate_magnet_ms = double(st.activate_magnet_ms);
                end
            end
            if isfield(data, 'rotate_board_ms')
                obj.simulation_timing.rotate_board_ms = double(data.rotate_board_ms);
            end
            if isfield(data, 'move_arm_ms')
                obj.simulation_timing.move_arm_ms = double(data.move_arm_ms);
            end
            if isfield(data, 'activate_magnet_ms')
                obj.simulation_timing.activate_magnet_ms = double(data.activate_magnet_ms);
            end

            obj.app_ui = ui;
            obj.execution_retries = retries;
            if isfield(data, 'board_geometry') && isstruct(data.board_geometry)
                bg = data.board_geometry;
                if isfield(bg, 'angles'), obj.board_geometry.angles = reshape(double(bg.angles), 1, []); end
                if isfield(bg, 'reference_axis_deg'), obj.board_geometry.reference_axis_deg = double(bg.reference_axis_deg); end
                if isfield(bg, 'image_width'), obj.board_geometry.image_width = double(bg.image_width); end
                if isfield(bg, 'image_height'), obj.board_geometry.image_height = double(bg.image_height); end
                if isfield(bg, 'board_radius'), obj.board_geometry.board_radius = double(bg.board_radius); end
                if isfield(bg, 'slot_radius'), obj.board_geometry.slot_radius = double(bg.slot_radius); end
                if isfield(bg, 'washer_radius'), obj.board_geometry.washer_radius = double(bg.washer_radius); end
                if isfield(bg, 'inner_hole_radius'), obj.board_geometry.inner_hole_radius = double(bg.inner_hole_radius); end
            end
        end

        function saved = persist_rotation_biases(obj)
            % PERSIST_ROTATION_BIASES Merge learned fields into the latest live config.
            % Call only after a complete, verified transfer. Simulation never saves.
            saved = false;
            if obj.simulation || strcmp(obj.config_file, 'in-memory-struct')
                return;
            end
            temporary = '';
            fid = -1;
            try
                alignment = ConfigManager.validate_rotation_alignment( ...
                    obj.rotation_alignment, obj.rotation_alignment);
                data = jsondecode(fileread(obj.config_file));
                if ~isstruct(data) || ~isscalar(data)
                    error('ConfigManager:InvalidFile', 'Configuration must be a scalar JSON object.');
                end
                if ~isfield(data, 'rotation_alignment')
                    data.rotation_alignment = struct();
                elseif ~isstruct(data.rotation_alignment) || ~isscalar(data.rotation_alignment)
                    error('ConfigManager:InvalidFile', 'rotation_alignment must be a scalar JSON object.');
                end
                data.rotation_alignment.positive_bias_deg = alignment.positive_bias_deg;
                data.rotation_alignment.negative_bias_deg = alignment.negative_bias_deg;
                % Validate against current on-disk limits before replacing anything.
                ConfigManager(struct('rotation_alignment', data.rotation_alignment));
                [folder, ~, ~] = fileparts(obj.config_file);
                if isempty(folder), folder = pwd; end
                temporary = [tempname(folder), '.json'];
                fid = fopen(temporary, 'w', 'n', 'UTF-8');
                if fid < 0, error('ConfigManager:WriteFailed', 'Could not create temporary configuration.'); end
                json_text = jsonencode(data, 'PrettyPrint', true);
                count = fprintf(fid, '%s', json_text);
                status = fclose(fid); fid = -1;
                if count < numel(json_text) || status ~= 0
                    error('ConfigManager:WriteFailed', 'Could not finish writing configuration.');
                end
                % Atomic same-filesystem replacement keeps the old file intact if
                % the filesystem cannot perform the replacement. Do not fall back
                % to deleting the destination before a move.
                options = javaArray('java.nio.file.CopyOption', 2);
                options(1) = javaMethod('valueOf', 'java.nio.file.StandardCopyOption', 'ATOMIC_MOVE');
                options(2) = javaMethod('valueOf', 'java.nio.file.StandardCopyOption', 'REPLACE_EXISTING');
                javaMethod('move', 'java.nio.file.Files', ...
                    javaObject('java.io.File', temporary).toPath(), ...
                    javaObject('java.io.File', obj.config_file).toPath(), options);
                temporary = '';
                obj.raw_data = data;
                saved = true;
            catch err
                if fid >= 0, fclose(fid); end
                if ~isempty(temporary) && exist(temporary, 'file') == 2
                    delete(temporary);
                end
                warning('ConfigManager:RotationBiasSaveFailed', ...
                    'Learned board rotation biases were not saved: %s', err.message);
            end
        end

        function [color_matrix, color_names] = get_color_matrix(obj)
            % GET_COLOR_MATRIX Returns Nx3 matrix of canonical RGB values and 1xN cell array of names.
            names = obj.color_order;
            N = numel(names);
            color_matrix = zeros(N, 3);
            color_names = cell(1, N);
            for i = 1:N
                c_name = lower(strtrim(names{i}));
                color_names{i} = c_name;
                if isfield(obj.canonical_colors, c_name)
                    color_matrix(i, :) = reshape(double(obj.canonical_colors.(c_name)), 1, 3);
                end
            end
        end

        function cmap = get_color_map(obj)
            % GET_COLOR_MAP Returns containers.Map mapping color name to 1x3 RGB vector.
            [mat, names] = obj.get_color_matrix();
            cmap = containers.Map('KeyType', 'char', 'ValueType', 'any');
            for i = 1:numel(names)
                cmap(names{i}) = mat(i, :);
            end
        end
    end

    methods (Static)
        function alignment = validate_rotation_alignment(source, alignment)
            % VALIDATE_ROTATION_ALIGNMENT Merge known scalar settings and check bounds.
            if ~isstruct(source) || ~isscalar(source)
                error('ConfigManager:InvalidRotationAlignment', 'rotation_alignment must be a scalar object.');
            end
            if isfield(source,'fit_tolerance_deg')
                alignment.fit_tolerance_deg = source.fit_tolerance_deg;
            end
            fields = fieldnames(alignment);
            for k = 1:numel(fields)
                name = fields{k};
                if isfield(source, name), alignment.(name) = source.(name); end
                value = alignment.(name);
                if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ~isfinite(value)
                    error('ConfigManager:InvalidRotationAlignment', ...
                        'rotation_alignment.%s must be a finite real scalar.', name);
                end
                alignment.(name) = double(value);
            end
            a = alignment;
            if isfield(a,'fit_tolerance_deg') && ...
                    (a.fit_tolerance_deg <= 0 || a.fit_tolerance_deg >= a.association_limit_deg)
                error('ConfigManager:InvalidRotationAlignment', ...
                    'rotation_alignment.fit_tolerance_deg must be positive and below the association limit.');
            end
            if a.tolerance_deg <= 0 || a.association_limit_deg <= a.tolerance_deg || ...
                    a.association_limit_deg >= 30 || a.max_corrections < 0 || ...
                    a.max_corrections ~= fix(a.max_corrections) || ...
                    a.max_correction_deg <= 0 || a.max_correction_deg > a.association_limit_deg || ...
                    a.learning_rate < 0 || a.learning_rate > 1 || ...
                    a.compensation_bound_deg < 0 || a.compensation_bound_deg > a.association_limit_deg || ...
                    abs(a.positive_bias_deg) > a.compensation_bound_deg || ...
                    abs(a.negative_bias_deg) > a.compensation_bound_deg
                error('ConfigManager:InvalidRotationAlignment', ...
                    'Rotation alignment limits, retry count, learning rate, or bias bounds are inconsistent.');
            end
        end

        function cfg = load(config_input)
            % LOAD Static factory method to load a ConfigManager instance.
            if nargin < 1 || isempty(config_input)
                config_input = ConfigManager.default_config_path();
            end
            cfg = ConfigManager(config_input);
        end

        function def_path = default_config_path()
            % DEFAULT_CONFIG_PATH Returns the default simulation JSON config path.
            def_path = ConfigManager.resolve_config_path('config_simulation.json');
            if isempty(def_path)
                def_path = fullfile('configs', 'app', 'config_simulation.json');
            end
        end

        function resolved = resolve_config_path(filepath)
            % RESOLVE_CONFIG_PATH Resolves a config filename against direct path
            % or configs/app/<filename> (including 'config_<name>.json' or '<name>.json').
            resolved = '';
            if isempty(filepath)
                return;
            end
            fp = strtrim(char(filepath));
            candidates = {
                fp, ...
                fullfile('configs', 'app', fp), ...
                fullfile('configs', 'app', [fp, '.json']), ...
                fullfile('configs', 'app', ['config_', fp, '.json'])
            };
            for i = 1:numel(candidates)
                if exist(candidates{i}, 'file') == 2
                    resolved = candidates{i};
                    return;
                end
            end
        end
    end
end
