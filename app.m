function varargout = app(cam_input)
% =========================================================================
% ECE 4950 - Washer Sorting Operator Interface
% Modular Object-Oriented Application Backend & Two-Panel Operator UI
% =========================================================================
%
% Usage:
%   app                                        % Launch interface using configs/app/config_simulation.json
%   app('configs/app/config_simulation.json')  % Launch interface from JSON config file
%   app('config_simulation.json')              % Also resolves from configs/app/ automatically
%   app('synthetic')                           % Launch interface in simulation mode
%   app(cam_obj)                               % Launch interface with specified webcam or camera struct
%   fig = app(...)                             % Returns UI figure handle
%   [fig, gs] = app(...)                       % Returns UI figure handle and GameState instance
%
% Modular Architecture:
%   - ConfigManager   : JSON configuration loader and parameter schema
%   - GameState       : Single source of truth for washer colors, board state, and linked lists
%   - BoardController : Hardware control (rotate_board, activate_magnet, move_arm) & simulation engine
%   - VisionSystem    : CV board reader, washer qualification, and step-by-step verification
%   - MoveExecutor    : 0° piece movement orchestrator and CV verification runner
% =========================================================================

    % Housekeeping: Close existing instances of this figure without touching other figures
    delete(findall(groot, 'Type', 'figure', 'Name', 'Washer Sorting Operator Interface'));
    delete(findall(groot, 'Type', 'figure', 'Name', 'Angle and Color Selection Table'));

    %% 1. INITIAL DATA CONFIGURATION, CONFIGMANAGER & GAMESTATE
    if nargin < 1 || isempty(cam_input)
        config_mgr = ConfigManager();
        cam_override = [];
    elseif isa(cam_input, 'ConfigManager')
        config_mgr = cam_input;
        cam_override = [];
    elseif ischar(cam_input) || isstring(cam_input)
        str_arg = strtrim(char(cam_input));
        resolved_cfg = ConfigManager.resolve_config_path(str_arg);
        if ~isempty(resolved_cfg)
            config_mgr = ConfigManager(resolved_cfg);
            cam_override = [];
        elseif any(strcmpi(str_arg, {'synthetic', 'simulation', '--simulation', 'mock'}))
            config_mgr = ConfigManager('synthetic');
            cam_override = 'synthetic';
        elseif any(strcmpi(str_arg, {'hardware', 'live', '--hardware', 'camera', 'main'}))
            config_mgr = ConfigManager('hardware');
            cam_override = [];
        else
            config_mgr = ConfigManager('hardware');
            cam_override = str_arg;
        end
    else
        config_mgr = ConfigManager('hardware');
        cam_override = cam_input;
    end

    % Initialize GameState from ConfigManager (single source of truth for washer colors)
    gameState = GameState(config_mgr);
    angles = gameState.available_positions;
    pos_labels = arrayfun(@(a) sprintf('%d°', a), angles, 'UniformOutput', false);

    % Default initial current slots to "Not Read" prior to READ BOARD
    init_current_col = repmat({'Not Read'}, 6, 1);
    init_new_col     = repmat({'Select Washer'}, 6, 1);

    % Standard template colors for programmatic test helper (load_template_fn)
    template_current_colors = {'empty', 'yellow', 'black', 'red', 'blue', 'green'};
    template_new_colors     = {'blue', 'green', 'black', 'red', 'empty', 'yellow'};

    table_data = [pos_labels', init_current_col, init_new_col];
    gameState.current_configuration = init_current_col;
    gameState.desired_configuration = init_new_col;
    gameState.update_linked_lists();
    assignin('base', 'gameState', gameState);

    %% 2. MODULAR BACKEND INITIALIZATION (BoardController, VisionSystem, MoveExecutor)
    boardController = BoardController(gameState, config_mgr, cam_override, [], true);
    visionSystem    = VisionSystem(gameState, config_mgr);
    moveExecutor    = MoveExecutor(boardController, visionSystem, gameState, config_mgr);

    first_frame = boardController.background_frame;
    gameState.images.image_background = first_frame;
    [img_h, img_w, ~] = size(first_frame);
    cx = img_w / 2;
    cy = img_h / 2;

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
        'Position', [15, 285, 420, 210], ...
        'FontSize', 12, ...
        'Data', table_data);

    uit.CellSelectionCallback = @(~, event) table_cell_selected(event);
    uit.CellEditCallback      = @(~, event) table_cell_edited(event);

    solve_status = uilabel(panel_left, 'Position', [15, 251, 420, 27], ...
        'Text', '', 'FontWeight', 'bold', 'FontColor', [0.10, 0.42, 0.20]);
    solve_diagnostics = uitextarea(panel_left, 'Position', [15, 15, 420, 230], ...
        'Editable', 'off', 'Visible', 'off', 'FontColor', [0.65, 0.10, 0.12], ...
        'BackgroundColor', [1, 1, 1], 'Tooltip', 'Board operation errors');

    %% 5. RIGHT PANE CONTROLS
    solve_in_progress = false;
    arm_command_in_progress = false;
    closing = false;
    reference_dragging = false;
    ax_video = uiaxes(panel_right, ...
        'Position', [15, 220, 435, 275], ...
        'XTick', [], 'YTick', [], ...
        'Box', 'on');
    hold(ax_video, 'on');

    btn_capture = uibutton(panel_right, 'push', ...
        'Text', 'CAPTURE BACKGROUND', ...
        'FontWeight', 'bold', 'FontSize', 14, ...
        'Position', [15, 175, 435, 36]);
    capture_status = uilabel(panel_right, ...
        'Text', 'Clear washers from the board before capturing.', ...
        'Position', [15, 135, 435, 36], ...
        'WordWrap', 'on', 'FontSize', 11, 'FontColor', [0.25, 0.25, 0.25]);
    if ~config_mgr.app_ui.enable_background_capture
        btn_capture.Visible = 'off';
        btn_capture.Enable = 'off';
        capture_status.Visible = 'off';
    end

    btn_read = uibutton(panel_right, 'push', ...
        'Text', 'READ BOARD', ...
        'FontWeight', 'bold', ...
        'FontSize', 15, ...
        'Position', [15, 80, 435, 52], ...
        'BackgroundColor', [0.15, 0.45, 0.75], ...
        'FontColor', [1, 1, 1]);

    btn_solve = uibutton(panel_right, 'push', ...
        'Text', 'SOLVE BOARD', ...
        'FontWeight', 'bold', ...
        'FontSize', 15, ...
        'Position', [15, 15, 435, 52], ...
        'BackgroundColor', [0.15, 0.60, 0.25], ...
        'FontColor', [1, 1, 1], ...
        'Enable', 'on');

    btn_arm = uibutton(panel_right, 'push', 'Tag', 'armToggle', ...
        'Position', [345, 175, 105, 36], 'FontWeight', 'bold', ...
        'ButtonPushedFcn', @(~, ~) toggle_arm());
    if arm_toggle_enabled()
        btn_capture.Position(3) = 320;
    else
        btn_arm.Visible = 'off';
    end
    refresh_arm_button();

    %% 6. CALLBACK ATTACHMENTS
    btn_read.ButtonPushedFcn  = @(~, ~) read_board();
    btn_solve.ButtonPushedFcn = @(~, ~) solve_board();
    btn_capture.ButtonPushedFcn = @(~, ~) capture_background();
    fig.WindowButtonMotionFcn = @(~, ~) on_mouse_motion();
    fig.WindowButtonUpFcn = @(~, ~) end_reference_drag();
    fig.CloseRequestFcn       = @(~, ~) cleanup();

    moveExecutor.frame_update_callback = @(frm, washers) update_stream_and_overlays(frm, washers);

    %% 7. VIDEO STREAM TIMER INITIALIZATION
    h_img = [];
    alignment = [];
    h_overlays = gobjects(0);
    h_alignment_vector = gobjects(0);
    detection_centers = zeros(0, 2);

    % Render initial live frame
    render_video_frame(boardController.get_frame());

    % Start stream timer (10 Hz)
    vidTimer = timer(...
        'ExecutionMode', 'fixedRate', ...
        'Period', 0.1, ...
        'TimerFcn', @(~, ~) stream_tick());

    try
        start(vidTimer);
    catch
    end

    function ov = get_current_overlays()
        if isempty(h_overlays)
            ov = gobjects(0);
        else
            ov = h_overlays(isvalid(h_overlays));
        end
    end

    %% 8. POPULATE FIGURE USERDATA FOR AUTOMATED TESTING & EXTERNAL CONTROL
    fig.UserData = struct();
    fig.UserData.table = uit;
    fig.UserData.panel_left = panel_left;
    fig.UserData.panel_right = panel_right;
    fig.UserData.ax_video = ax_video;
    fig.UserData.btn_read = btn_read;
    fig.UserData.btn_solve = btn_solve;
    fig.UserData.solve_status = solve_status;
    fig.UserData.solve_diagnostics = solve_diagnostics;
    fig.UserData.btn_capture = btn_capture;
    fig.UserData.btn_arm = btn_arm;
    fig.UserData.capture_status = capture_status;
    fig.UserData.capture_background_fn = @capture_background;
    fig.UserData.start_reference_drag_fn = @start_reference_drag;
    fig.UserData.move_reference_drag_fn = @move_reference_drag;
    fig.UserData.end_reference_drag_fn = @end_reference_drag;
    fig.UserData.read_board_fn = @read_board;
    fig.UserData.solve_board_fn = @solve_board;
    fig.UserData.select_new_washer_fn = @select_new_washer;
    fig.UserData.reset_new_config_fn = @reset_new_config;
    fig.UserData.load_template_fn = @load_template;
    fig.UserData.set_current_colors_fn = @set_current_colors;
    fig.UserData.get_available_colors_fn = @(varargin) get_row_available_colors(varargin{:});
    fig.UserData.get_overlays_fn = @get_current_overlays;
    fig.UserData.last_solve_button_state_during_run = struct();
    fig.UserData.gameState = gameState;
    fig.UserData.configManager = config_mgr;
    fig.UserData.boardController = boardController;
    fig.UserData.visionSystem = visionSystem;
    fig.UserData.moveExecutor = moveExecutor;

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
    %  NESTED UI & CONTROLLER FUNCTIONS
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

    function on_mouse_motion()
        if reference_dragging
            move_reference_drag();
        else
            on_mouse_hover();
        end
    end

    function start_reference_drag()
        if ~config_mgr.app_ui.enable_reference_drag || solve_in_progress
            return;
        end
        reference_dragging = true;
    end

    function move_reference_drag(point)
        if ~reference_dragging || ~config_mgr.app_ui.enable_reference_drag || solve_in_progress
            reference_dragging = false;
            return;
        end
        if nargin < 1
            point = ax_video.CurrentPoint(1,1:2);
        end
        if numel(point) ~= 2 || ~isreal(point) || any(~isfinite(point)) || ...
                point(1)<1 || point(1)>img_w || point(2)<1 || point(2)>img_h
            return;
        end
        delta = reshape(point,1,2)-[cx,cy];
        if norm(delta)<2, return; end
        angle = mod(atan2d(-delta(2),delta(1)),360);
        if abs(angle-config_mgr.board_geometry.reference_axis_deg)<1e-8, return; end
        config_mgr.board_geometry.reference_axis_deg = angle;
        alignment.setAngle(angle);
        % A previous board read maps colors using the previous calibration.
        uit.Data(:,2) = repmat({'Not Read'},6,1);
        delete(h_overlays(isvalid(h_overlays)));
        h_overlays = gobjects(0);
        draw_alignment_vector();
        sync_all_and_update_ui(false);
        fprintf('[ALIGNMENT] Reference angle: %.3f degrees\n',angle);
    end

    function end_reference_drag()
        reference_dragging = false;
    end

    function on_mouse_hover()
        if ~isvalid(fig) || ~isvalid(uit)
            return;
        end
        try
            cp = fig.CurrentPoint;
            tbl_x = panel_left.Position(1) + uit.Position(1);
            tbl_y = panel_left.Position(2) + uit.Position(2);
            tbl_w = uit.Position(3);
            tbl_h = uit.Position(4);

            if cp(1) >= tbl_x && cp(1) <= (tbl_x + tbl_w) && ...
               cp(2) >= tbl_y && cp(2) <= (tbl_y + tbl_h)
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

        [c_norm, ~] = GameState.parse_pair(val_str, angles(row));

        [avail_for_row, ~] = get_row_available_colors(row);
        if ~any(strcmpi(avail_for_row, c_norm))
            fprintf('[BOARD CONFIGURATION] Color "%s" is not available for slot %s. Reverting to "%s".\n', ...
                c_norm, pos_labels{row}, char(prev_val));
            uit.Data{row, 3} = prev_val;
            update_new_config_dropdown([]);
            return;
        end

        uit.Data{row, 3} = c_norm;

        % Deterministic autofill when remaining unassigned slots have only 1 unique color left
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
        % Sets the 6 CURRENT column color names, synchronizes BoardController,
        % and resets NEW CONFIG to "Select Washer".
        assert(iscell(color_list) && numel(color_list) == 6, ...
            'color_list must be a 6-element cell array of color names.');
        clean_list = cell(1, 6);
        for k_c = 1:6
            [c_clean, ~] = GameState.parse_pair(color_list{k_c}, angles(k_c));
            uit.Data{k_c, 2} = c_clean;
            uit.Data{k_c, 3} = 'Select Washer';
            clean_list{k_c} = c_clean;
        end
        boardController.set_board_colors(clean_list);
        render_video_frame(boardController.get_frame());
        update_new_config_dropdown([]);
        sync_all_and_update_ui(true);
    end

    function reset_new_config()
        for k_res = 1:6
            uit.Data{k_res, 3} = 'Select Washer';
        end
        update_new_config_dropdown([]);
        sync_all_and_update_ui(true);
    end

    function load_template()
        % Loads standard template matching config_template.json and syncs simulated board
        boardController.set_board_colors(template_current_colors);
        for k_tpl = 1:6
            uit.Data{k_tpl, 2} = template_current_colors{k_tpl};
            uit.Data{k_tpl, 3} = template_new_colors{k_tpl};
        end
        render_video_frame(boardController.get_frame());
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
        [ll_init, ll_final] = gameState.update_linked_lists();
        assignin('base', 'gameState', gameState);

        if print_to_terminal
            if any(strcmpi(current_col, 'Not Read'))
                fprintf('[LINKED LIST STATE] Initial LL (Not Read): %s\n', strjoin(reshape(current_col, 1, []), '->'));
            else
                fprintf('[LINKED LIST STATE] Initial LL: %s\n', ll_init.chain);
            end
            if any(strcmpi(new_col, 'Select Washer'))
                disp_new = reshape(new_col, 1, []);
                fprintf('[LINKED LIST STATE] Final LL (in progress): %s\n', strjoin(disp_new, '->'));
            else
                fprintf('[LINKED LIST STATE] Final LL:   %s\n', ll_final.chain);
            end
        end
    end

    function stream_tick()
        if closing || ~isvalid(fig) || ~isvalid(ax_video)
            cleanup();
            return;
        end
        try
            frame = boardController.get_frame();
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

            alignment = BoardAlignmentOverlay(ax_video, [img_h,img_w], config_mgr.board_geometry);
            if config_mgr.app_ui.enable_reference_drag
                set(alignment.Reference, 'HitTest','on', 'PickableParts','visible', ...
                    'ButtonDownFcn', @(~,~) start_reference_drag());
            end
            ax_video.Visible = 'off';
        else
            set(h_img, 'CData', frame);
        end
    end

    function draw_valid_washer_overlays(valid_washers)
        if ~isvalid(ax_video), return; end
        delete(h_overlays(isvalid(h_overlays)));
        h_overlays = gobjects(0);
        detection_centers = zeros(0, 2);

        if isempty(valid_washers)
            draw_alignment_vector();
            return;
        end

        num_objs = numel(valid_washers);
        new_overlays = gobjects(2 * num_objs, 1);
        overlay_count = 0;

        for obj_idx = 1:num_objs
            w_obj = valid_washers(obj_idx);
            q_color = double(w_obj.quantized_rgb);
            c_name = w_obj.color_name;
            snapped_ang = w_obj.snapped_angle;

            h_c = plot(ax_video, w_obj.x, w_obj.y, 'yo', ...
                'MarkerSize', 8, 'LineWidth', 2, 'MarkerFaceColor', q_color / 255);
            h_t = text(ax_video, w_obj.x + 12, w_obj.y, ...
                sprintf('%s (%d°)', c_name, snapped_ang), ...
                'Color', 'yellow', 'FontWeight', 'bold', 'FontSize', 10);

            overlay_count = overlay_count + 1;
            new_overlays(overlay_count) = h_c;
            overlay_count = overlay_count + 1;
            new_overlays(overlay_count) = h_t;
        end
        h_overlays = new_overlays(1:overlay_count);
        detection_centers = [[valid_washers.x].', [valid_washers.y].'];
        draw_alignment_vector();
    end

    function draw_alignment_vector()
        delete(h_alignment_vector(isvalid(h_alignment_vector)));
        h_alignment_vector = gobjects(0);
        if ~isfield(config_mgr.app_ui, 'enable_alignment_vector') || ...
                ~config_mgr.app_ui.enable_alignment_vector || isempty(detection_centers)
            return;
        end

        x = alignment.Reference.XData;
        y = alignment.Reference.YData;
        origin = [x(1), y(1)];
        axis_vector = [diff(x), diff(y)];
        offsets = detection_centers - origin;
        radii = vecnorm(offsets, 2, 2);
        eligible = all(isfinite(offsets), 2) & radii > 0;
        if ~any(eligible), return; end
        offsets = offsets(eligible, :);
        [~, nearest] = max((offsets * axis_vector.') ./ radii(eligible));
        offset = offsets(nearest, :);
        arrow_origin = origin + offset;
        fraction = max(0, min(1, (offset * axis_vector.') / sum(axis_vector.^2)));
        vector = fraction * axis_vector - offset;
        if norm(vector) < 1e-6, return; end
        h_alignment_vector = quiver(ax_video, arrow_origin(1), arrow_origin(2), vector(1), vector(2), 0, ...
            'Color', [0.65 0.75 0.79], 'LineWidth', 0.75, 'Tag', 'boardAlignmentVector', ...
            'HitTest', 'off', 'PickableParts', 'none');
    end

    function update_stream_and_overlays(frame, valid_washers)
        render_video_frame(frame);
        if nargin >= 2
            draw_valid_washer_overlays(valid_washers);
        end
        refresh_arm_button();
        drawnow;
    end

    function read_board()
        if closing || ~isvalid(fig) || solve_in_progress, return; end
        refresh_board(true);
    end

    function refresh_board(reset_target)
        % READ BOARD: Captures current frame, runs VisionSystem washer detection
        % and qualification, overlays valid washers, and populates CURRENT CONFIG.
        fprintf('\n[READ BOARD] Capturing frame and running washer detection pipeline...\n');
        drawnow;
        if closing || ~isvalid(fig), return; end

        draw_valid_washer_overlays([]);
        try
            frame = boardController.get_frame(true);
            render_video_frame(frame);
        catch ME
            fprintf(2, ['[READ BOARD] %s (%s)\nExpected a fresh RGB board frame. ' ...
                'Reference axis %.3f degrees. Detected angle unavailable.\n'], ...
                ME.message, ME.identifier, config_mgr.board_geometry.reference_axis_deg);
            rethrow(ME);
        end

        if isempty(gameState.images) || ~isfield(gameState.images, 'image_background') || isempty(gameState.images.image_background)
            bg = boardController.background_frame;
            gameState.images.image_background = bg;
        else
            bg = gameState.images.image_background;
        end

        try
            [slot_colors, valid_washers, ~, ~] = visionSystem.read_board(frame, bg, false);
        catch ME
            fprintf(2, '[READ BOARD] %s (%s)\n', ME.message, ME.identifier);
            rethrow(ME);
        end

        % Overlay only valid detected washers onto the video stream
        draw_valid_washer_overlays(valid_washers);

        uit.Data(:, 2) = slot_colors(:);
        if reset_target
            uit.Data(:, 3) = repmat({'Select Washer'}, 6, 1);
        end

        update_new_config_dropdown([]);
        sync_all_and_update_ui(true);

        detected_count = numel(valid_washers);
        fprintf('[READ BOARD] Detection complete: identified %d valid washers.\n', detected_count);
    end

    function capture_background()
        if ~config_mgr.app_ui.enable_background_capture, return; end
        if solve_in_progress
            capture_status.Text = 'Background capture unavailable while solving.';
            return;
        end
        try
            candidate = boardController.capture_background_frame(true);
            if ~(isnumeric(candidate) || islogical(candidate)) || ...
                    isempty(candidate) || ~isreal(candidate) || ...
                    ndims(candidate) ~= 3 || ...
                    ~isequal(size(candidate), [img_h, img_w, 3]) || ...
                    ~all(isfinite(candidate(:)))
                error('app:InvalidBackground', ...
                    'Camera must return a finite real RGB image matching the video dimensions.');
            end
            % Commit both references only after acquisition and validation succeed.
            boardController.background_frame = candidate;
            gameState.images.image_background = candidate;
            draw_valid_washer_overlays([]);
            capture_status.Text = 'Background captured for this session. Clear washers before recapturing.';
            capture_status.FontColor = [0.1, 0.45, 0.2];
        catch ME
            capture_status.Text = sprintf('Capture failed: %s', ME.message);
            capture_status.FontColor = [0.75, 0.1, 0.1];
        end
    end

    function toggle_arm()
        if closing || ~isvalid(fig) || ~arm_toggle_enabled() || ...
                solve_in_progress || arm_command_in_progress
            return;
        end
        arm_command_in_progress = true;
        restore_arm = onCleanup(@() finish_arm_command());
        refresh_arm_button();
        target = 'up';
        if isequal(boardController.arm_position, 'up')
            target = 'down';
        end
        try
            boardController.move_arm(target);
        catch ME
            fprintf(2, '[ARM] Could not move %s from last successful angle %.3f degrees: %s (%s)\n', ...
                target, boardController.arm_angle_deg, ME.message, ME.identifier);
        end
    end

    function finish_arm_command()
        arm_command_in_progress = false;
        refresh_arm_button();
    end

    function refresh_arm_button()
        if closing || ~isvalid(btn_arm), return; end
        if isequal(boardController.arm_position, 'up')
            btn_arm.Text = 'Lower Arm';
        else
            btn_arm.Text = 'Raise Arm';
        end
        if arm_toggle_enabled() && ~solve_in_progress && ~arm_command_in_progress
            btn_arm.Enable = 'on';
        else
            btn_arm.Enable = 'off';
        end
    end

    function enabled = arm_toggle_enabled()
        enabled = isfield(config_mgr.app_ui, 'enable_arm_toggle') && config_mgr.app_ui.enable_arm_toggle;
    end

    function solve_board()
        % Plan, execute and verify the moves, then reread the observed board.
        if closing || ~isvalid(fig) || solve_in_progress || arm_command_in_progress, return; end
        solve_status.Text = '';
        solve_diagnostics.Value = {''};
        solve_diagnostics.Visible = 'off';
        if ~isequal(boardController.arm_position, 'up')
            msg = sprintf(['Raise the arm before solving. ' ...
                'Last successful arm angle %.3f degrees. Expected up at %.3f degrees.'], ...
                boardController.arm_angle_deg, config_mgr.arm_thresholds.up_deg);
            fprintf(2, '[SOLVE BOARD] %s\n', msg);
            show_solve_error(msg);
            return;
        end
        end_reference_drag();
        solve_in_progress = true;
        refresh_arm_button();
        restore_btn = onCleanup(@() restore_solve_button());
        btn_capture.Enable = 'off';
        btn_read.Enable = 'off';
        uit.ColumnEditable = [false, false, false];
        btn_solve.Enable = 'off';
        btn_solve.Text = 'SOLVING...';
        btn_solve.BackgroundColor = [0.6, 0.6, 0.6];
        drawnow;
        if closing || ~isvalid(fig), return; end

        if isvalid(fig) && isstruct(fig.UserData)
            fig.UserData.last_solve_button_state_during_run = struct( ...
                'Enable', char(btn_solve.Enable), ...
                'Text', char(btn_solve.Text), ...
                'BackgroundColor', btn_solve.BackgroundColor);
        end

        % 1. Verify CURRENT CONFIG has been read
        if any(strcmpi(uit.Data(:, 2), 'Not Read'))
            msg = 'Cannot solve yet: please press READ BOARD to read the current board state first.';
            fprintf('\n[SOLVE BOARD] ALERT: %s\n', msg);
            show_solve_error(msg);
            return;
        end

        % 2. Verify all NEW CONFIG positions have been filled out
        if any(strcmpi(uit.Data(:, 3), 'Select Washer')) || any(cellfun(@isempty, uit.Data(:, 3)))
            msg = 'Cannot solve yet: please finish selecting washers in NEW CONFIG.';
            fprintf('\n[SOLVE BOARD] ALERT: %s\n', msg);
            show_solve_error(msg);
            return;
        end

        fprintf('\n======================================================\n');
        fprintf('  SOLVING BOARD CONFIGURATION\n');
        fprintf('======================================================\n');

        total_solve_tic = tic;

        solved = false;
        try
            sync_all_and_update_ui(true);
            if boardController.is_simulation
                boardController.set_board_colors(uit.Data(:, 2)');
            end
            cfg = gameState.to_algorithm_config();
            solver_opts = struct('magnet_cost_per_activation', config_mgr.solver.magnet_cost_per_activation);
            res = washer_algorithm(cfg, config_mgr.solver.verbosity, solver_opts);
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

                % Execute physical/simulated moves via 0° station with step-by-step CV verification
                draw_valid_washer_overlays([]);
                exec_report = moveExecutor.execute_solution(res, uit.Data(:, 2), uit.Data(:, 3));
                if closing || ~isvalid(fig), return; end
                moveExecutor.check_cancelled();
                gameState.solve_result.execution_report = exec_report;

                solved = true;
                solve_status.Text = 'Board solved.';

                total_elapsed_s = toc(total_solve_tic);
                fprintf('[SOLVE BOARD] Total Solve Time: %.4f s (%.2f ms)\n', ...
                    total_elapsed_s, total_elapsed_s * 1000);
            else
                total_elapsed_s = toc(total_solve_tic);
                fprintf('[SOLVE BOARD] SOLVE INCOMPLETE. Cost: %d in %d steps (Elapsed: %.4f s).\n', ...
                    res.total_cost, res.total_steps, total_elapsed_s);
                show_solve_error('Solve incomplete. The solver did not find a complete move sequence.');
            end
        catch ME
            if strcmp(ME.identifier, 'MoveExecutor:Cancelled')
                fprintf('[SOLVE BOARD] Solve cancelled. Arm and magnet retained; manual recovery required.\n');
                return;
            end
            msg = sprintf('Solver / Execution Error: %s (%s)', ME.message, ME.identifier);
            fprintf(2, '[SOLVE BOARD] %s\n', msg);
            if closing || ~isvalid(fig), return; end
            show_solve_error(msg);
        end

        try
            refresh_board(solved);
        catch ME
            if closing || ~isvalid(fig), return; end
            show_solve_error(sprintf('Board reread failed: %s (%s)', ME.message, ME.identifier));
            uit.Data(:, 2) = repmat({'Not Read'}, 6, 1);
            if solved
                uit.Data(:, 3) = repmat({'Select Washer'}, 6, 1);
            end
            update_new_config_dropdown([]);
            sync_all_and_update_ui(false);
        end
    end

    function show_solve_error(message)
        paragraphs = splitlines(string(message));
        if strcmp(solve_diagnostics.Visible, 'on')
            paragraphs = [string(solve_diagnostics.Value(:)); ""; paragraphs];
        end
        solve_diagnostics.Value = cellstr(paragraphs);
        solve_diagnostics.Visible = 'on';
    end

    function restore_solve_button()
        solve_in_progress = false;
        if closing || ~isvalid(fig), return; end
        refresh_arm_button();
        btn_read.Enable = 'on';
        uit.ColumnEditable = col_editable;
        if isvalid(btn_capture)
            if config_mgr.app_ui.enable_background_capture
                btn_capture.Enable = 'on';
            else
                btn_capture.Enable = 'off';
            end
        end
        if isvalid(fig) && isvalid(btn_solve)
            btn_solve.Enable = 'on';
            btn_solve.Text = 'SOLVE BOARD';
            btn_solve.BackgroundColor = [0.15, 0.60, 0.25];
            drawnow;
        end
    end

    function cleanup()
        closing = true;
        moveExecutor.request_cancel();
        end_reference_drag();
        try
            if ~isempty(vidTimer) && isvalid(vidTimer)
                stop(vidTimer);
                delete(vidTimer);
            end
        catch
        end
        try
            if ~isempty(boardController.cam) && isobject(boardController.cam) && isvalid(boardController.cam)
                boardController.cam = [];
            end
        catch
        end
        try
            delete(fig);
        catch
        end
    end

end
