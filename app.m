function varargout = app(cam_input)
% =========================================================================
% ECE 4950 - Washer Sorting Operator Interface
% Simplified Two-Panel Configuration Table & Board Control Interface
% =========================================================================
%
% Usage:
%   app                  % Launch interface (auto-detects camera or falls back to synthetic)
%   app('synthetic')     % Launch interface using synthetic 6-slot turntable board
%   app(cam_obj)         % Launch interface with specified webcam or camera struct
%   fig = app(...)       % Returns UI figure handle
%   [fig, gs] = app(...) % Returns UI figure handle and GameState instance
%
% Layout:
%   - Left Pane (BOARD CONFIGURATION):
%       * 3-Column Washer Table: POS (0°-300°), CURRENT (color), NEW CONFIG (dynamic dropdown)
%       * NEW CONFIG starts as "Select Washer", dynamically lists available colors,
%         and autofills when remaining slots are deterministic.
%   - Right Pane (BOARD CONTROL):
%       * Live camera feed / synthetic turntable with alignment axis & origin (no header)
%       * READ BOARD: Captures frame, runs CV pipeline, updates CURRENT with color names
%       * SOLVE BOARD: Greys out ("SOLVING...") while solving; prints linked lists & solver
%         trace to the MATLAB terminal.
% =========================================================================

    % Housekeeping: Close existing instances of this figure without touching other figures
    delete(findall(groot, 'Type', 'figure', 'Name', 'Washer Sorting Operator Interface'));
    delete(findall(groot, 'Type', 'figure', 'Name', 'Angle and Color Selection Table'));

    %% 1. INITIAL DATA CONFIGURATION & GAMESTATE
    angles = [0, 60, 120, 180, 240, 300];
    pos_labels = arrayfun(@(a) sprintf('%d°', a), angles, 'UniformOutput', false);

    % Default available colors: red, green, blue, yellow, black, with one empty space
    default_available_colors = {'red', 'green', 'blue', 'yellow', 'black', 'empty'};

    color_definitions = {
        'red',    [160,  50,  35];
        'green',  [100, 150, 140];
        'blue',   [ 30,  50, 110];
        'yellow', [190, 160,  80];
        'black',  [ 15,  15,  15];
        'white',  [255, 255, 255];
        'empty',  [205, 205, 205]
    };

    all_color_values = cell2mat(color_definitions(:, 2));

    % Initialize or load GameState
    if exist('GameState', 'class') == 8
        gameState = GameState();
    else
        gameState = struct();
    end
    gameState.available_positions = angles;
    gameState.available_colors = all_color_values(1:5, :); % Washer RGBs (excluding white/empty)
    if isprop(gameState, 'default_color_pool') || isfield(gameState, 'default_color_pool')
        gameState.default_color_pool = default_available_colors;
    end
    gameState.images = struct('image_background', []);
    gameState.detected_objects = [];
    gameState.solve_result = struct();

    % Default initial current colors (5 washer colors + 1 empty space)
    template_current_colors = {'empty', 'yellow', 'black', 'red', 'blue', 'green'};
    template_new_colors     = {'blue', 'green', 'black', 'red', 'empty', 'yellow'};

    % Table displays only color names in CURRENT, and initially "Select Washer" in NEW CONFIG
    init_current_col = reshape(template_current_colors, 6, 1);
    init_new_col     = repmat({'Select Washer'}, 6, 1);

    table_data = [pos_labels', init_current_col, init_new_col];
    gameState.current_configuration = init_current_col;
    gameState.desired_configuration = init_new_col;
    if isa(gameState, 'GameState')
        gameState.update_linked_lists();
    end
    assignin('base', 'gameState', gameState);

    %% 2. HARDWARE / CAMERA INITIALIZATION
    cam = [];
    is_synthetic = false;

    if nargin >= 1 && ~isempty(cam_input)
        if ischar(cam_input) || isstring(cam_input)
            if strcmpi(cam_input, 'synthetic') || strcmpi(cam_input, 'mock')
                is_synthetic = true;
            else
                try
                    cam = webcam(char(cam_input));
                catch
                    is_synthetic = true;
                end
            end
        elseif isobject(cam_input) || isstruct(cam_input)
            cam = cam_input;
        end
    else
        % Auto-detect webcam (Brio 100 first, then default), fallback to synthetic
        try
            cam = webcam('Brio 100');
        catch
            try
                cam = webcam();
            catch
                cam = [];
                is_synthetic = true;
            end
        end
    end

    % Acquire initial background frame
    if ~is_synthetic && ~isempty(cam)
        try
            first_frame = snapshot(cam);
        catch
            is_synthetic = true;
            first_frame = generate_synthetic_board('background');
        end
    else
        first_frame = generate_synthetic_board('background');
    end

    gameState.images.image_background = first_frame;
    [img_h, img_w, ~] = size(first_frame);
    cx = img_w / 2;
    cy = img_h / 2;
    ref_point_1 = [cx, cy];
    ref_point_2 = [img_w, cy];

    %% 3. CREATE MAIN UI FIGURE
    fig = uifigure('Name', 'Washer Sorting Operator Interface', ...
        'Position', [100, 100, 960, 560], ...
        'Resize', 'on', ...
        'Color', [0.95, 0.95, 0.96]);

    % Main Panels (Left: BOARD CONFIGURATION, Right: BOARD CONTROL)
    panel_left = uipanel(fig, ...
        'Title', 'BOARD CONFIGURATION', ...
        'FontWeight', 'bold', ...
        'FontSize', 12, ...
        'ForegroundColor', [0.15, 0.15, 0.15], ...
        'Position', [15, 15, 450, 530], ...
        'BackgroundColor', [1, 1, 1]);

    panel_right = uipanel(fig, ...
        'Title', 'BOARD CONTROL', ...
        'FontWeight', 'bold', ...
        'FontSize', 12, ...
        'ForegroundColor', [0.15, 0.15, 0.15], ...
        'Position', [480, 15, 465, 530], ...
        'BackgroundColor', [1, 1, 1]);

    %% 4. LEFT PANE CONTROLS (3-Column Table: POS | CURRENT CONFIG | NEW CONFIG)
    col_names = {'POS', 'CURRENT CONFIG', 'NEW CONFIG'};
    [init_dropdown_items, ~] = GameState.get_available_colors(init_current_col, init_new_col);
    col_format = {'char', 'char', init_dropdown_items};
    col_editable = [false, false, true];

    uit = uitable(panel_left, ...
        'ColumnName', col_names, ...
        'ColumnFormat', col_format, ...
        'ColumnEditable', col_editable, ...
        'ColumnWidth', {'1x', '2x', '3x'}, ...
        'RowName', [], ...
        'Position', [15, 15, 420, 480], ...
        'FontSize', 12, ...
        'Data', table_data);

    uit.CellSelectionCallback = @(~, event) table_cell_selected(event);
    uit.CellEditCallback      = @(~, event) table_cell_edited(event);

    %% 5. RIGHT PANE CONTROLS (Video Stream Axes, READ BOARD, SOLVE BOARD)

    % 1. Video Stream Axes directly inside BOARD CONTROL (no "VIDEO STREAM" header)
    ax_video = uiaxes(panel_right, ...
        'Position', [15, 150, 435, 345], ...
        'XTick', [], 'YTick', [], ...
        'Box', 'on');
    hold(ax_video, 'on');

    % 2. READ BOARD Button
    btn_read = uibutton(panel_right, 'push', ...
        'Text', 'READ BOARD', ...
        'FontWeight', 'bold', ...
        'FontSize', 15, ...
        'Position', [15, 80, 435, 52], ...
        'BackgroundColor', [0.15, 0.45, 0.75], ...
        'FontColor', [1, 1, 1]);

    % 3. SOLVE BOARD Button
    btn_solve = uibutton(panel_right, 'push', ...
        'Text', 'SOLVE BOARD', ...
        'FontWeight', 'bold', ...
        'FontSize', 15, ...
        'Position', [15, 15, 435, 52], ...
        'BackgroundColor', [0.15, 0.60, 0.25], ...
        'FontColor', [1, 1, 1], ...
        'Enable', 'on');

    %% 6. CALLBACK ATTACHMENTS
    btn_read.ButtonPushedFcn  = @(~, ~) read_board();
    btn_solve.ButtonPushedFcn = @(~, ~) solve_board();
    fig.WindowButtonMotionFcn = @(~, ~) on_mouse_hover();
    fig.CloseRequestFcn       = @(~, ~) cleanup();

    %% 7. VIDEO STREAM TIMER INITIALIZATION
    h_img = [];
    h_overlays = gobjects(0);

    % Render initial frame
    render_video_frame(first_frame);

    % Start stream timer (10 Hz)
    vidTimer = timer(...
        'ExecutionMode', 'fixedRate', ...
        'Period', 0.1, ...
        'TimerFcn', @(~, ~) stream_tick());

    try
        start(vidTimer);
    catch
        % Fallback for environments where timers are restricted
    end

    %% 8. POPULATE FIGURE USERDATA FOR AUTOMATED TESTING & EXTERNAL CONTROL
    fig.UserData = struct();
    fig.UserData.table = uit;
    fig.UserData.panel_left = panel_left;
    fig.UserData.panel_right = panel_right;
    fig.UserData.ax_video = ax_video;
    fig.UserData.btn_read = btn_read;
    fig.UserData.btn_solve = btn_solve;
    fig.UserData.read_board_fn = @read_board;
    fig.UserData.solve_board_fn = @solve_board;
    fig.UserData.select_new_washer_fn = @select_new_washer;
    fig.UserData.reset_new_config_fn = @reset_new_config;
    fig.UserData.load_template_fn = @load_template;
    fig.UserData.set_current_colors_fn = @set_current_colors;
    fig.UserData.get_available_colors_fn = @(varargin) get_row_available_colors(varargin{:});
    fig.UserData.last_solve_button_state_during_run = struct();
    fig.UserData.gameState = gameState;

    % Synchronize initial state and print linked list to terminal
    sync_all_and_update_ui(true);

    % Return figure handle and gameState if requested
    if nargout > 0
        varargout{1} = fig;
    end
    if nargout > 1
        varargout{2} = gameState;
    end

    %% =====================================================================
    %  NESTED IMPLEMENTATION FUNCTIONS
    %  =====================================================================

    function [avail_list, remaining_multiset] = get_row_available_colors(active_row)
        if nargin < 1
            active_row = [];
        end
        [avail_list, remaining_multiset] = GameState.get_available_colors( ...
            uit.Data(:, 2), uit.Data(:, 3), active_row);
    end

    function update_new_config_dropdown(active_row)
        if nargin < 1
            active_row = [];
        end
        [avail_list, ~] = get_row_available_colors(active_row);
        uit.ColumnFormat = {'char', 'char', avail_list};
    end

    function on_mouse_hover()
        % Dynamically update the NEW CONFIG dropdown list when hovering over
        % rows in the table so the user sees available options for that slot.
        if ~isvalid(fig) || ~isvalid(uit)
            return;
        end
        try
            cp = fig.CurrentPoint; % [x, y] in figure coordinates
            tbl_x = panel_left.Position(1) + uit.Position(1);
            tbl_y = panel_left.Position(2) + uit.Position(2);
            tbl_w = uit.Position(3);
            tbl_h = uit.Position(4);

            if cp(1) >= tbl_x && cp(1) <= (tbl_x + tbl_w) && ...
               cp(2) >= tbl_y && cp(2) <= (tbl_y + tbl_h)
                % Estimate hovered row from vertical position within table body
                header_h = 28;
                row_h = 26;
                rel_y_from_top = (tbl_y + tbl_h) - cp(2) - header_h;
                hovered_row = floor(rel_y_from_top / row_h) + 1;
                if hovered_row >= 1 && hovered_row <= 6
                    update_new_config_dropdown(hovered_row);
                    return;
                end
            end
            update_new_config_dropdown([]);
        catch
        end
    end

    function table_cell_selected(event)
        if isempty(event.Indices)
            return;
        end
        row = event.Indices(1);
        col = event.Indices(2);
        if col == 3
            update_new_config_dropdown(row);
        end
    end

    function table_cell_edited(event)
        % Fired when user selects a washer color in the NEW CONFIG column
        if isempty(event.Indices)
            return;
        end
        row = event.Indices(1);
        col = event.Indices(2);

        if col == 3
            val = event.NewData;
            prev_val = event.PreviousData;
            apply_new_config_selection(row, val, prev_val);
        end
    end

    function select_new_washer(row, color_val)
        % Programmatic helper to select a washer in NEW CONFIG (row 1..6)
        assert(row >= 1 && row <= 6, 'Row index must be between 1 and 6.');
        prev_val = uit.Data{row, 3};
        apply_new_config_selection(row, color_val, prev_val);
    end

    function apply_new_config_selection(row, raw_val, prev_val)
        if nargin < 3 || isempty(prev_val)
            prev_val = 'Select Washer';
        end

        val_str = strtrim(char(raw_val));
        if isempty(val_str) || strcmpi(val_str, 'Select Washer')
            uit.Data{row, 3} = 'Select Washer';
            update_new_config_dropdown([]);
            sync_all_and_update_ui(true);
            return;
        end

        % Normalize color name (supports plain color or '(color, angle)')
        [c_norm, ~] = GameState.parse_pair(val_str, angles(row));

        % Validate against available colors for this row
        [avail_for_row, ~] = get_row_available_colors(row);
        if ~any(strcmpi(avail_for_row, c_norm))
            fprintf('[BOARD CONFIGURATION] Color "%s" is not available for slot %s. Reverting to "%s".\n', ...
                c_norm, pos_labels{row}, char(prev_val));
            uit.Data{row, 3} = prev_val;
            update_new_config_dropdown([]);
            return;
        end

        % Assign color name to NEW CONFIG cell
        uit.Data{row, 3} = c_norm;

        % Check if remaining unassigned ("Select Washer") slots are deterministic
        unassigned_rows = find(strcmpi(uit.Data(:, 3), 'Select Washer') | cellfun(@isempty, uit.Data(:, 3)));
        if ~isempty(unassigned_rows)
            [~, rem_multiset] = get_row_available_colors([]);
            if numel(rem_multiset) == numel(unassigned_rows) && isscalar(unique(lower(rem_multiset)))
                auto_color = lower(strtrim(char(rem_multiset{1})));
                for u_idx = 1:numel(unassigned_rows)
                    r_u = unassigned_rows(u_idx);
                    uit.Data{r_u, 3} = auto_color;
                end
                slot_strs = pos_labels(unassigned_rows);
                fprintf('[BOARD CONFIGURATION] Deterministic autofill: set %s to "%s".\n', ...
                    strjoin(slot_strs, ', '), auto_color);
            end
        end

        update_new_config_dropdown([]);
        sync_all_and_update_ui(true);
    end

    function set_current_colors(color_list)
        % Sets the 6 CURRENT column color names and resets NEW CONFIG to "Select Washer"
        assert(iscell(color_list) && numel(color_list) == 6, ...
            'color_list must be a 6-element cell array of color names.');
        for k_c = 1:6
            [c_clean, ~] = GameState.parse_pair(color_list{k_c}, angles(k_c));
            uit.Data{k_c, 2} = c_clean;
            uit.Data{k_c, 3} = 'Select Washer';
        end
        update_new_config_dropdown([]);
        sync_all_and_update_ui(true);
    end

    function reset_new_config()
        % Resets all NEW CONFIG entries to "Select Washer"
        for k_res = 1:6
            uit.Data{k_res, 3} = 'Select Washer';
        end
        update_new_config_dropdown([]);
        sync_all_and_update_ui(true);
    end

    function load_template()
        % Loads standard template matching config_template.json (color names only)
        for k_tpl = 1:6
            uit.Data{k_tpl, 2} = template_current_colors{k_tpl};
            uit.Data{k_tpl, 3} = template_new_colors{k_tpl};
        end
        update_new_config_dropdown([]);
        sync_all_and_update_ui(true);
    end

    function sync_all_and_update_ui(print_to_terminal)
        if nargin < 1
            print_to_terminal = false;
        end

        current_col = uit.Data(:, 2);
        new_col     = uit.Data(:, 3);

        gameState.current_configuration = current_col;
        gameState.desired_configuration = new_col;

        if isa(gameState, 'GameState')
            [ll_init, ll_final] = gameState.update_linked_lists();
        else
            ll_init = GameState.to_circular_linked_list(current_col, angles);
            ll_final = GameState.to_circular_linked_list(new_col, angles);
            gameState.initial_linked_list = ll_init;
            gameState.final_linked_list = ll_final;
        end

        assignin('base', 'gameState', gameState);

        if print_to_terminal
            fprintf('[LINKED LIST STATE] Initial LL: %s\n', ll_init.chain);
            if any(strcmpi(new_col, 'Select Washer'))
                disp_new = reshape(new_col, 1, []);
                fprintf('[LINKED LIST STATE] Final LL (in progress): %s\n', strjoin(disp_new, '->'));
            else
                fprintf('[LINKED LIST STATE] Final LL:   %s\n', ll_final.chain);
            end
        end
    end

    function frame = get_active_frame(mode)
        if ~is_synthetic && ~isempty(cam)
            try
                if isobject(cam)
                    frame = snapshot(cam);
                    return;
                elseif isstruct(cam) && isfield(cam, 'snapshot') && isa(cam.snapshot, 'function_handle')
                    frame = cam.snapshot();
                    return;
                end
            catch
                % Fallback to synthetic if hardware read fails
            end
        end

        % Extract colors currently listed in the CURRENT column for synthetic drawing
        current_colors = cell(1, 6);
        for k_col = 1:6
            [c_name, ~] = GameState.parse_pair(uit.Data{k_col, 2}, angles(k_col));
            current_colors{k_col} = c_name;
        end
        frame = generate_synthetic_board(mode, current_colors);
    end

    function stream_tick()
        if ~isvalid(fig) || ~isvalid(ax_video)
            cleanup();
            return;
        end
        try
            frame = get_active_frame('live');
            render_video_frame(frame);
        catch
        end
    end

    function render_video_frame(frame)
        if ~isvalid(ax_video), return; end

        if isempty(h_img) || ~isvalid(h_img)
            cla(ax_video);
            h_img = imshow(frame, 'Parent', ax_video);
            hold(ax_video, 'on');

            % Green horizontal reference alignment axis
            plot(ax_video, [0, img_w], [cy, cy], 'g--', 'LineWidth', 1.5);

            % Red center origin dot
            plot(ax_video, cx, cy, 'r+', 'MarkerSize', 10, 'LineWidth', 2);
            ax_video.Visible = 'off';
        else
            set(h_img, 'CData', frame);
        end
    end

    function read_board()
        % READ BOARD: Captures current frame, executes image processing pipeline,
        % extracts washer centroids and colors, snaps to 60° slots, updates CURRENT
        % with color names only, and resets NEW CONFIG to "Select Washer".
        fprintf('\n[READ BOARD] Capturing frame and running washer detection pipeline...\n');
        drawnow;

        % 1. Acquire frame & background
        frame = get_active_frame('live');
        if isempty(gameState.images.image_background)
            bg = generate_synthetic_board('background');
            gameState.images.image_background = bg;
        else
            bg = gameState.images.image_background;
        end

        % 2. Run object detection
        washer_matrix = [
            160,  50,  35;   % red
            100, 150, 140;   % green
             30,  50, 110;   % blue
            190, 160,  80;   % yellow
             15,  15,  15    % black
        ];
        w_names = {'red', 'green', 'blue', 'yellow', 'black'};

        [objects, imgs] = image_processing.get_objects_from_image(bg, frame);
        gameState.images = imgs;

        slot_colors = repmat({'empty'}, 1, 6);

        % Clear previous overlays
        delete(h_overlays(isvalid(h_overlays)));
        h_overlays = gobjects(0);

        if ~isempty(objects)
            num_objs = length(objects);
            new_overlays = gobjects(2 * num_objs, 1);
            overlay_count = 0;

            for obj_idx = 1:num_objs
                % Color quantization
                [~, q_color] = image_processing.quantize_object_color(objects(obj_idx).rgb_mean, washer_matrix);
                [is_m, min_idx] = ismember(q_color, washer_matrix, 'rows');
                if is_m
                    c_name = w_names{min_idx};
                else
                    c_name = 'unknown';
                end
                objects(obj_idx).color_name = c_name;

                % Angle relative to horizontal reference axis
                ang = image_processing.calculate_angle(ref_point_2, ref_point_1, [objects(obj_idx).x, objects(obj_idx).y]);
                if ang < 0, ang = ang + 360; end
                snapped_ang = mod(round(ang / 60) * 60, 360);
                objects(obj_idx).angle = ang;
                objects(obj_idx).snapped_angle = snapped_ang;

                % Map to nearest 60° slot
                [~, slot_idx] = min(abs(angles - snapped_ang));
                slot_colors{slot_idx} = c_name;

                % Draw centroid marker and text label on ax_video
                h_c = plot(ax_video, objects(obj_idx).x, objects(obj_idx).y, 'yo', ...
                    'MarkerSize', 8, 'LineWidth', 2, 'MarkerFaceColor', q_color / 255);
                h_t = text(ax_video, objects(obj_idx).x + 12, objects(obj_idx).y, ...
                    sprintf('%s (%d°)', c_name, snapped_ang), ...
                    'Color', 'yellow', 'FontWeight', 'bold', 'FontSize', 10);

                overlay_count = overlay_count + 1;
                new_overlays(overlay_count) = h_c;
                overlay_count = overlay_count + 1;
                new_overlays(overlay_count) = h_t;
            end
            h_overlays = new_overlays(1:overlay_count);
        end

        % Update GameState detected objects
        gameState.detected_objects = objects;

        % 3. Update table CURRENT column with color names only & reset NEW CONFIG to "Select Washer"
        for k_slot = 1:6
            uit.Data{k_slot, 2} = slot_colors{k_slot};
            uit.Data{k_slot, 3} = 'Select Washer';
        end

        % 4. Update dynamic dropdown & synchronize linked lists to terminal
        update_new_config_dropdown([]);
        sync_all_and_update_ui(true);

        detected_count = length(objects);
        fprintf('[READ BOARD] Detection complete: identified %d washers.\n', detected_count);
    end

    function solve_board()
        % SOLVE BOARD: Greys out and disables button while solving ("SOLVING..."),
        % prints circular linked list representations and washer_algorithm trace
        % to the terminal, and restores the button when finished.
        btn_solve.Enable = 'off';
        btn_solve.Text = 'SOLVING...';
        btn_solve.BackgroundColor = [0.6, 0.6, 0.6];
        drawnow;

        % Record button state during solve for verification / testing
        if isvalid(fig) && isstruct(fig.UserData)
            fig.UserData.last_solve_button_state_during_run = struct( ...
                'Enable', char(btn_solve.Enable), ...
                'Text', char(btn_solve.Text), ...
                'BackgroundColor', btn_solve.BackgroundColor);
        end

        restore_btn = onCleanup(@() restore_solve_button());

        % Check that NEW CONFIG has no remaining "Select Washer" entries
        if any(strcmpi(uit.Data(:, 3), 'Select Washer'))
            fprintf('\n[SOLVE BOARD] Cannot solve yet: please finish selecting washers in NEW CONFIG.\n');
            return;
        end

        fprintf('\n======================================================\n');
        fprintf('  SOLVING BOARD CONFIGURATION\n');
        fprintf('======================================================\n');

        % Synchronize latest table states and print linked lists to terminal
        sync_all_and_update_ui(true);

        % Convert to solver config
        if isa(gameState, 'GameState')
            cfg = gameState.to_algorithm_config();
        else
            ll_init = GameState.to_circular_linked_list(uit.Data(:, 2), angles);
            ll_final = GameState.to_circular_linked_list(uit.Data(:, 3), angles);
            cfg = struct('initial_position', ll_init.position_struct, 'final_position', ll_final.position_struct);
        end

        % Run washer_algorithm (outputs detailed trace to terminal with 'HIGH')
        try
            res = washer_algorithm(cfg, 'HIGH');
            gameState.solve_result = res;
            assignin('base', 'gameState', gameState);
            assignin('base', 'solve_result', res);

            if res.is_solved
                step_descs = cell(1, length(res.steps));
                for s = 1:length(res.steps)
                    st = res.steps(s);
                    step_descs{s} = sprintf('[%d] Move %s (Cost %d)', s, upper(st.chosen_washer), st.cost_breakdown.total_cost);
                end
                fprintf('[SOLVE BOARD] SOLVE SUCCESS! Steps: %d | Total Move Cost: %d | Ref: %s (Score: %d/6)\n', ...
                    res.total_steps, res.total_cost, upper(res.reference_washer), res.reference_score);
                if ~isempty(step_descs)
                    fprintf('[SOLVE BOARD] Move Sequence: %s\n', strjoin(step_descs, ' -> '));
                end
            else
                fprintf('[SOLVE BOARD] SOLVE INCOMPLETE. Cost: %d in %d steps.\n', res.total_cost, res.total_steps);
            end
        catch ME
            fprintf('[SOLVE BOARD] Solver Error: %s\n', ME.message);
        end
    end

    function restore_solve_button()
        if isvalid(fig) && isvalid(btn_solve)
            btn_solve.Enable = 'on';
            btn_solve.Text = 'SOLVE BOARD';
            btn_solve.BackgroundColor = [0.15, 0.60, 0.25];
            drawnow;
        end
    end

    function cleanup()
        try
            if ~isempty(vidTimer) && isvalid(vidTimer)
                stop(vidTimer);
                delete(vidTimer);
            end
        catch
        end
        try
            if ~isempty(cam) && isobject(cam) && isvalid(cam)
                clear cam;
            end
        catch
        end
        try
            delete(fig);
        catch
        end
    end

    function frame = generate_synthetic_board(mode, washer_color_list)
        % GENERATE_SYNTHETIC_BOARD Creates a synthetic 640x480 RGB image of
        % the 6-slot turntable board, supporting offline headless testing.
        H = 480; W = 640;
        frame = uint8(220 * ones(H, W, 3));

        b_cx = W / 2; b_cy = H / 2; R = 185;
        [xx, yy] = meshgrid(1:W, 1:H);
        dist_sq = (xx - b_cx).^2 + (yy - b_cy).^2;
        board_mask = dist_sq <= R^2;
        border_mask = dist_sq <= R^2 & dist_sq >= (R - 3)^2;

        for c = 1:3
            slice = frame(:,:,c);
            slice(board_mask) = 205;
            slice(border_mask) = 90;
            frame(:,:,c) = slice;
        end

        % Background mode generates empty board
        if strcmp(mode, 'background')
            return;
        end

        % Default washer colors if not passed
        if nargin < 2 || isempty(washer_color_list)
            washer_color_list = {'empty', 'yellow', 'black', 'red', 'blue', 'green'};
        end

        washer_rgb_map = containers.Map(...
            {'red', 'green', 'blue', 'yellow', 'black'}, ...
            {[160, 50, 35], [100, 150, 140], [30, 50, 110], [190, 160, 80], [15, 15, 15]});

        r_pos = 110;
        washer_r = 40;
        inner_hole_r = 14;

        for k = 1:min(length(washer_color_list), 6)
            c_name = lower(strtrim(washer_color_list{k}));
            if strcmp(c_name, 'empty') || ~isKey(washer_rgb_map, c_name)
                continue;
            end

            w_rgb = washer_rgb_map(c_name);
            ang = angles(k);
            wx = b_cx + r_pos * cosd(ang);
            wy = b_cy + r_pos * sind(ang);

            w_dist_sq = (xx - wx).^2 + (yy - wy).^2;
            w_mask = w_dist_sq <= washer_r^2;
            hole_mask = w_dist_sq <= inner_hole_r^2;
            border_w = w_dist_sq <= washer_r^2 & w_dist_sq >= (washer_r - 2)^2;

            for c = 1:3
                slice = frame(:,:,c);
                slice(w_mask) = w_rgb(c);
                slice(hole_mask) = 205;
                slice(border_w) = max(0, w_rgb(c) - 40);
                frame(:,:,c) = slice;
            end
        end
    end

end
