% GameState.m
% Central state container for the washer sorting application.
% Manages hardware camera streams, detected CV objects, board configurations,
% circular linked list graph representations, and washer algorithm solver results.
% Acts as the single source of truth for washer colors and quantization values.

classdef GameState < handle
    properties
        % Existing properties preserved for full backward compatibility
        images = struct()
        detected_objects = []
        desired_configuration = []
        available_positions = [0, 60, 120, 180, 240, 300]
        available_colors = []

        % Enhanced properties for Issue #3 & Issue #5
        current_configuration = []
        default_color_pool = {'red', 'green', 'blue', 'yellow', 'black', 'empty'}
        initial_linked_list = struct()
        final_linked_list = struct()
        solve_result = struct()

        % Issue #5: Single source of truth for color quantization & configuration
        color_names = {'red', 'green', 'blue', 'yellow', 'black'}
        color_map = []
        config = []
    end

    methods
        function obj = GameState(config_input)
            % GAMESTATE Construct a GameState instance, optionally from a ConfigManager or JSON path.
            if nargin < 1 || isempty(config_input)
                if exist('ConfigManager', 'class') == 8 && ~isempty(ConfigManager.resolve_config_path('config_simulation.json'))
                    cfg = ConfigManager();
                    obj.initialize_from_config(cfg);
                else
                    obj.set_default_colors();
                end
            else
                if isa(config_input, 'ConfigManager')
                    obj.initialize_from_config(config_input);
                elseif exist('ConfigManager', 'class') == 8
                    cfg = ConfigManager(config_input);
                    obj.initialize_from_config(cfg);
                else
                    obj.set_default_colors();
                end
            end
        end

        function set_default_colors(obj)
            % SET_DEFAULT_COLORS Initializes canonical colors if ConfigManager is absent.
            obj.color_names = {'red', 'green', 'blue', 'yellow', 'black'};
            obj.available_colors = [
                160,  50,  35;
                100, 150, 140;
                 50,  100, 140;
                190, 160,  80;
                 15,  15,  15
            ];
            obj.default_color_pool = {'red', 'green', 'blue', 'yellow', 'black', 'empty'};
            obj.color_map = containers.Map( ...
                obj.color_names, ...
                {[160, 50, 35], [100, 150, 140], [50, 100, 140], [190, 160, 80], [15, 15, 15]});
            obj.current_configuration = repmat({'Not Read'}, 6, 1);
            obj.desired_configuration = repmat({'Select Washer'}, 6, 1);
        end

        function initialize_from_config(obj, cfg)
            % INITIALIZE_FROM_CONFIG Populates GameState from a ConfigManager instance.
            obj.config = cfg;
            if ~isempty(cfg.board_geometry) && isfield(cfg.board_geometry, 'angles')
                obj.available_positions = cfg.board_geometry.angles;
            end
            [c_mat, c_names] = cfg.get_color_matrix();
            obj.available_colors = c_mat;
            obj.color_names = c_names;
            obj.default_color_pool = cfg.default_color_pool;
            obj.color_map = cfg.get_color_map();
            obj.current_configuration = repmat({'Not Read'}, numel(obj.available_positions), 1);
            obj.desired_configuration = repmat({'Select Washer'}, numel(obj.available_positions), 1);
        end

        function [c_mat, c_names] = get_quantization_colors(obj)
            % GET_QUANTIZATION_COLORS Returns canonical RGB matrix and color names from GameState.
            if isempty(obj.available_colors) || isempty(obj.color_names)
                obj.set_default_colors();
            end
            c_mat = obj.available_colors;
            c_names = obj.color_names;
        end

        function tf = is_board_read(obj)
            % IS_BOARD_READ Returns true if current_configuration has been populated by READ BOARD.
            if isempty(obj.current_configuration)
                tf = false;
                return;
            end
            tf = ~any(strcmpi(strtrim(obj.current_configuration), 'Not Read')) && ...
                 ~any(strcmpi(strtrim(obj.current_configuration), 'notread'));
        end

        function [ll_init, ll_final] = update_linked_lists(obj)
            % UPDATE_LINKED_LISTS Synchronizes initial_linked_list and
            % final_linked_list from current_configuration and desired_configuration.
            angles = obj.available_positions;
            if isempty(angles)
                angles = [0, 60, 120, 180, 240, 300];
            end

            % 1. Initial Linked List
            if ~isempty(obj.current_configuration)
                obj.initial_linked_list = GameState.to_circular_linked_list(obj.current_configuration, angles);
            elseif ~isempty(obj.detected_objects)
                obj.initial_linked_list = GameState.to_circular_linked_list(obj.detected_objects, angles);
            else
                obj.initial_linked_list = GameState.to_circular_linked_list({}, angles);
            end

            % 2. Final Linked List
            if ~isempty(obj.desired_configuration)
                obj.final_linked_list = GameState.to_circular_linked_list(obj.desired_configuration, angles);
            else
                obj.final_linked_list = GameState.to_circular_linked_list({}, angles);
            end

            ll_init = obj.initial_linked_list;
            ll_final = obj.final_linked_list;
        end

        function cfg = to_algorithm_config(obj)
            % TO_ALGORITHM_CONFIG Converts current and desired configurations
            % into the in-memory struct format expected by washer_algorithm.
            [ll_init, ll_final] = obj.update_linked_lists();
            cfg = struct(...
                'initial_position', ll_init.position_struct, ...
                'final_position', ll_final.position_struct);
        end
    end

    methods (Static)
        function pair_str = format_pair(color, angle)
            % FORMAT_PAIR Formats color and angle into canonical '(color, angle)' string.
            %
            % Examples:
            %   format_pair('red', 0)     -> '(red, 0)'
            %   format_pair('GREEN', 300) -> '(green, 300)'
            %   format_pair([], 240)      -> '(empty, 240)'

            if isempty(color)
                c_str = 'empty';
            elseif iscell(color) && ~isempty(color)
                c_str = lower(strtrim(char(color{1})));
            else
                c_str = lower(strtrim(char(color)));
            end

            if isempty(c_str)
                c_str = 'empty';
            end

            if nargin < 2 || isempty(angle)
                deg = 0;
            elseif ischar(angle) || isstring(angle)
                deg_num = regexprep(char(angle), '[^-0-9]', '');
                if isempty(deg_num)
                    deg = 0;
                else
                    deg = round(str2double(deg_num));
                end
            else
                deg = round(double(angle));
            end

            pair_str = sprintf('(%s, %d)', c_str, deg);
        end

        function [color, angle] = parse_pair(val, default_angle)
            % PARSE_PAIR Parses a cell, string, or struct into [color, angle].
            %
            % Supports:
            %   '(red, 0)'     -> 'red', 0
            %   '(green, 300)' -> 'green', 300
            %   'red'          -> 'red', default_angle
            %   'Red'          -> 'red', default_angle
            %   'empty'        -> 'empty', default_angle
            %   '(empty, 240)' -> 'empty', 240
            %   'Not Read'     -> 'empty', default_angle

            if nargin < 2 || isempty(default_angle)
                default_angle = 0;
            end

            if iscell(val) && ~isempty(val)
                val = val{1};
            end

            if isempty(val)
                color = 'empty';
                angle = default_angle;
                return;
            end

            if isstruct(val)
                if isfield(val, 'color')
                    color = lower(strtrim(char(val.color)));
                elseif isfield(val, 'color_name')
                    color = lower(strtrim(char(val.color_name)));
                else
                    color = 'empty';
                end

                if isfield(val, 'angle')
                    angle = double(val.angle);
                elseif isfield(val, 'snapped_angle')
                    angle = double(val.snapped_angle);
                else
                    angle = default_angle;
                end
                return;
            end

            if isnumeric(val)
                color = 'empty';
                angle = double(val);
                return;
            end

            val_str = strtrim(char(val));
            if strcmpi(val_str, 'Select Washer') || strcmpi(val_str, 'selectwasher') || ...
               strcmpi(val_str, 'Not Read') || strcmpi(val_str, 'notread')
                color = 'empty';
                angle = default_angle;
                return;
            end

            % 1. Match canonical pattern: (color, angle) or color, angle
            tok = regexp(val_str, '^\(?\s*([a-zA-Z]+)\s*[,:\s]\s*(-?\d+)\s*\)?$', 'tokens');
            if ~isempty(tok)
                color = lower(strtrim(tok{1}{1}));
                angle = str2double(tok{1}{2});
                return;
            end

            % 2. Match plain word: (color) or color
            tok_word = regexp(val_str, '^\(?\s*([a-zA-Z]+)\s*\)?$', 'tokens');
            if ~isempty(tok_word)
                color = lower(strtrim(tok_word{1}{1}));
                angle = default_angle;
                return;
            end

            % 3. Extract text and digits separately if messy input
            c_letters = regexprep(val_str, '[^a-zA-Z]', '');
            d_digits = regexprep(val_str, '[^-0-9]', '');

            if ~isempty(c_letters)
                color = lower(c_letters);
            else
                color = 'empty';
            end

            if ~isempty(d_digits)
                angle = str2double(d_digits);
            else
                angle = default_angle;
            end
        end

        function ll = to_circular_linked_list(config, angles, varargin)
            % TO_CIRCULAR_LINKED_LIST Converts various board configuration
            % representations into a standardized circular linked list struct.
            % Detected-object structs may be scalar or arrays.

            if nargin < 2 || isempty(angles)
                angles = [0, 60, 120, 180, 240, 300];
            end
            angles = sort(reshape(double(angles), 1, []));
            N = length(angles);

            % Default all slots to 'empty'
            slot_colors = repmat({'empty'}, 1, N);

            % Handle GameState instance passed as config
            if isa(config, 'GameState')
                if ~isempty(config.current_configuration)
                    config = config.current_configuration;
                elseif ~isempty(config.desired_configuration)
                    config = config.desired_configuration;
                elseif ~isempty(config.detected_objects)
                    config = config.detected_objects;
                else
                    config = {};
                end
            end

            % Process config by data type
            if isempty(config)
                % Remain all 'empty'

            elseif isa(config, 'containers.Map')
                for i = 1:N
                    ang = angles(i);
                    val = '';
                    if isKey(config, ang)
                        val = config(ang);
                    elseif isKey(config, num2str(ang))
                        val = config(num2str(ang));
                    elseif isKey(config, sprintf('x%d', ang))
                        val = config(sprintf('x%d', ang));
                    end
                    if ~isempty(val)
                        [c, ~] = GameState.parse_pair(val, ang);
                        slot_colors{i} = c;
                    end
                end

            elseif isstruct(config) && isscalar(config) && ~isfield(config, 'color_name') && ~isfield(config, 'color')
                % Scalar struct with angle-based fieldnames (e.g. x0, x60 or 0, 60)
                fn = fieldnames(config);
                for f = 1:length(fn)
                    key = fn{f};
                    digits_str = regexprep(key, '[^0-9]', '');
                    if ~isempty(digits_str)
                        ang = str2double(digits_str);
                        [~, idx] = min(abs(angles - ang));
                        val = config.(key);
                        [c, ~] = GameState.parse_pair(val, ang);
                        slot_colors{idx} = c;
                    end
                end

            elseif isstruct(config)
                % Scalar or array of detected objects
                for k = 1:length(config)
                    item = config(k);
                    [c, ~] = GameState.parse_pair(item, 0);
                    if isfield(item, 'angle') && ~isempty(item.angle)
                        ang = double(item.angle);
                        if ang < 0, ang = ang + 360; end
                        [~, idx] = min(abs(angles - ang));
                        slot_colors{idx} = c;
                    elseif isfield(item, 'snapped_angle') && ~isempty(item.snapped_angle)
                        ang = double(item.snapped_angle);
                        [~, idx] = min(abs(angles - ang));
                        slot_colors{idx} = c;
                    elseif k <= N
                        slot_colors{k} = c;
                    end
                end

            elseif iscell(config)
                [num_rows, num_cols] = size(config);

                if num_rows == 1 || num_cols == 1
                    % 1D vector of entries
                    len = max(num_rows, num_cols);
                    for i = 1:min(len, N)
                        val = config{i};
                        [c, ~] = GameState.parse_pair(val, angles(i));
                        slot_colors{i} = c;
                    end

                elseif num_cols == 2
                    % 2D table {angle, color} or {color, angle}.
                    % Numeric angles must be real finite scalars; text keeps legacy parsing.
                    for r = 1:num_rows
                        val1 = config{r, 1};
                        val2 = config{r, 2};
                        numeric_angle1 = isnumeric(val1);
                        numeric_angle2 = isnumeric(val2);
                        % Empty numeric colors yield to an explicit opposite angle.
                        if numeric_angle1 && isempty(val1)
                            numeric_angle1 = ~((numeric_angle2 && ~isempty(val2)) || ...
                                ((ischar(val2) || isstring(val2)) && ...
                                ~isempty(regexp(char(val2), '\d+', 'once'))));
                        end
                        if numeric_angle2 && isempty(val2)
                            numeric_angle2 = ~((numeric_angle1 && ~isempty(val1)) || ...
                                ((ischar(val1) || isstring(val1)) && ...
                                ~isempty(regexp(char(val1), '\d+', 'once'))));
                        end
                        if numeric_angle1 || numeric_angle2
                            if numeric_angle1
                                ang = val1;
                                color_value = val2;
                            else
                                ang = val2;
                                color_value = val1;
                            end
                            if ~isreal(ang) || ~isscalar(ang) || ~isfinite(ang)
                                error('GameState:InvalidAngle', ...
                                    'Numeric board angles must be real finite scalars.');
                            end
                            ang = double(ang);
                            [c, ~] = GameState.parse_pair(color_value, ang);
                        elseif ~isempty(regexp(char(val1), '\d+', 'once'))
                            ang_digits = regexprep(char(val1), '[^0-9]', '');
                            ang = str2double(ang_digits);
                            [c, ~] = GameState.parse_pair(val2, ang);
                        else
                            ang_digits = regexprep(char(val2), '[^0-9]', '');
                            if ~isempty(ang_digits)
                                ang = str2double(ang_digits);
                            else
                                ang = angles(min(r, N));
                            end
                            [c, ~] = GameState.parse_pair(val1, ang);
                        end
                        [~, idx] = min(abs(angles - ang));
                        slot_colors{idx} = c;
                    end

                elseif num_cols >= 3
                    % 3-column table from UI: {POS, CURRENT, NEW}
                    if ~isempty(varargin) && isnumeric(varargin{1})
                        col_idx = varargin{1};
                    else
                        col_idx = 2;
                    end
                    for r = 1:min(num_rows, N)
                        val = config{r, col_idx};
                        [c, ~] = GameState.parse_pair(val, angles(r));
                        slot_colors{r} = c;
                    end
                end
            end

            % Ensure all colors are lowercase trimmed strings
            for i = 1:N
                if isempty(slot_colors{i})
                    slot_colors{i} = 'empty';
                else
                    slot_colors{i} = lower(strtrim(char(slot_colors{i})));
                end
            end

            % Build formatted pairs
            pairs = cell(1, N);
            for i = 1:N
                pairs{i} = GameState.format_pair(slot_colors{i}, angles(i));
            end

            % Build circular nodes
            nodes = struct(...
                'index', cell(1, N), ...
                'angle', cell(1, N), ...
                'color', cell(1, N), ...
                'pair', cell(1, N), ...
                'next', cell(1, N), ...
                'prev', cell(1, N), ...
                'next_angle', cell(1, N), ...
                'prev_angle', cell(1, N));

            for i = 1:N
                next_idx = 1 + mod(i, N);
                prev_idx = 1 + mod(i - 2, N);

                nodes(i).index = i;
                nodes(i).angle = angles(i);
                nodes(i).color = slot_colors{i};
                nodes(i).pair = pairs{i};
                nodes(i).next = next_idx;
                nodes(i).prev = prev_idx;
                nodes(i).next_angle = angles(next_idx);
                nodes(i).prev_angle = angles(prev_idx);
            end

            % Arrow-separated string from index 1 (0°)
            chain = strjoin(slot_colors, '->');

            % Position struct compatible with washer_algorithm
            pos_struct = struct();
            for i = 1:N
                pos_struct.(sprintf('x%d', angles(i))) = slot_colors{i};
            end

            % Angle containers.Map
            angle_map = containers.Map('KeyType', 'double', 'ValueType', 'char');
            for i = 1:N
                angle_map(angles(i)) = slot_colors{i};
            end

            % Assemble output struct
            ll = struct();
            ll.angles = angles;
            ll.colors = slot_colors;
            ll.pairs = pairs;
            ll.nodes = nodes;
            ll.chain = chain;
            ll.position_struct = pos_struct;
            ll.angle_map = angle_map;
            ll.get_chain_from = @(ref, varargin) GameState.format_chain_from(ll, ref, varargin{:});
        end

        function chain = format_chain_from(ll, ref, mode)
            % FORMAT_CHAIN_FROM Returns arrow-separated chain starting from
            % a specified washer color, angle, or index.

            if nargin < 3 || isempty(mode)
                mode = 'direct';
            end
            mode = lower(string(mode));

            N = length(ll.angles);
            idx = 1;

            if isnumeric(ref) && isscalar(ref)
                if ismember(ref, 1:N) && ~ismember(ref, ll.angles)
                    idx = round(ref);
                else
                    [~, idx] = min(abs(ll.angles - ref));
                end
            elseif ischar(ref) || isstring(ref)
                ref_str = lower(strtrim(char(ref)));
                match = find(strcmp(ll.colors, ref_str), 1);
                if ~isempty(match)
                    idx = match;
                else
                    d = regexprep(ref_str, '[^0-9]', '');
                    if ~isempty(d)
                        ang = str2double(d);
                        [~, idx] = min(abs(ll.angles - ang));
                    end
                end
            end

            ordered = cell(1, N);
            if mode == "relative" || mode == "readme"
                for k = 1:N
                    pos = 1 + mod(idx - 1 + (k - 2), N);
                    ordered{k} = ll.colors{pos};
                end
            else
                for k = 1:N
                    pos = 1 + mod(idx - 1 + (k - 1), N);
                    ordered{k} = ll.colors{pos};
                end
            end

            chain = strjoin(ordered, '->');
        end

        function [avail_list, remaining_multiset] = get_available_colors(current_colors, new_colors, active_row)
            % GET_AVAILABLE_COLORS Computes remaining available colors for NEW CONFIG
            % based on original colors (current_colors, defaulting to red, green,
            % blue, yellow, black, empty) and colors already used in new_colors.

            default_pool = {'red', 'green', 'blue', 'yellow', 'black', 'empty'};

            % Determine base multiset from current_colors if valid (and read), else default_pool
            base_pool = default_pool;
            if nargin >= 1 && ~isempty(current_colors) && iscell(current_colors)
                parsed_curr = cell(1, numel(current_colors));
                valid_count = 0;
                for i = 1:numel(current_colors)
                    raw_val = current_colors{i};
                    if ~isempty(raw_val)
                        raw_str = strtrim(char(raw_val));
                        if ~strcmpi(raw_str, 'Select Washer') && ...
                           ~strcmpi(raw_str, 'Not Read') && ...
                           ~strcmpi(raw_str, 'notread')
                            [c_i, ~] = GameState.parse_pair(raw_val, 0);
                            if ~isempty(c_i)
                                valid_count = valid_count + 1;
                                parsed_curr{valid_count} = c_i;
                            end
                        end
                    end
                end
                if valid_count == 6
                    base_pool = parsed_curr(1:6);
                end
            end

            if nargin < 3
                active_row = [];
            end

            % Remove colors already selected in new_colors (one instance per match)
            remaining_multiset = base_pool;
            if nargin >= 2 && ~isempty(new_colors) && iscell(new_colors)
                for r = 1:numel(new_colors)
                    if ~isempty(active_row) && r == active_row
                        continue;
                    end
                    val = new_colors{r};
                    if isempty(val)
                        continue;
                    end
                    val_str = strtrim(char(val));
                    if strcmpi(val_str, 'Select Washer') || isempty(val_str)
                        continue;
                    end
                    [used_c, ~] = GameState.parse_pair(val_str, 0);
                    match_idx = find(strcmpi(remaining_multiset, used_c), 1, 'first');
                    if ~isempty(match_idx)
                        remaining_multiset(match_idx) = [];
                    end
                end
            end

            % Build unique available list ordered canonically (default_pool order first, then any extras)
            unique_avail = {};
            for k = 1:numel(default_pool)
                c_cand = default_pool{k};
                if any(strcmpi(remaining_multiset, c_cand))
                    unique_avail{end + 1} = c_cand; %#ok<AGROW>
                end
            end
            for k = 1:numel(remaining_multiset)
                c_cand = lower(strtrim(char(remaining_multiset{k})));
                if ~any(strcmpi(unique_avail, c_cand))
                    unique_avail{end + 1} = c_cand; %#ok<AGROW>
                end
            end

            avail_list = [{'Select Washer'}, unique_avail];
        end
    end
end
