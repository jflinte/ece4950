function varargout = cv_tuner(cam_input, config_path, board_controller)
% CV_TUNER Standalone Computer Vision Tuner & Calibration UI Application
% =========================================================================
% ECE 4950 - Milestone / Final Design CV Calibration Tool
%
% Usage:
%   cv_tuner                % Open CV Tuner (auto-detects webcam, fallback to synthetic)
%   cv_tuner('synthetic')   % Open CV Tuner using the synthetic test board generator
%   cv_tuner(cam_obj)       % Use a camera object or a struct with a zero-arg snapshot callback
%   cv_tuner('synthetic', config_path) % Load calibration from JSON
%   fig = cv_tuner(...)     % Return figure handle
%
% Features:
%   - 3-Panel Visual Display:
%       * Background Image (ax_bg)
%       * Processed Frame with Color-Matched Masks & Centroid Overlays (ax_cv)
%       * Live Video Stream with Reference Alignment Axis & Origin Point (ax_live)
%   - Interactive Buttons:
%       * "Capture Background" (updates reference background)
%       * "Read Image" (runs detection pipeline, extracts masks & angles)
%       * "Move Motor" (safely transmits angle to Simulink model if open)
%       * "Pause/Resume Stream" (toggles periodic video timer)
%   - Interactive Inspector:
%       * Dropdown & Table for detected objects
%       * Click-to-select on centroid markers or colored masks in ax_cv
%       * Real-time metrics: Area, Centroid (X, Y), Angle, Bounding Box,
%         Raw RGB Mean with preview swatch, Quantized Color with swatch,
%         Quantization Distance (L1 RGB), and Filter Pass/Fail evaluation.
%   - Tuning Parameters:
%       * Area Min, Area Max, Color Threshold, and IoU Threshold controls
%   - Robust Lifecycle:
%       * Clean timer deletion, webcam release, and figure close handling.
% =========================================================================

    % Housekeeping: Close existing instances of CV Tuner
    close(findall(groot, 'Type', 'figure', 'Name', 'Computer Vision Tuner'));

    %% 1. INITIALIZE DATA & GAMESTATE
    if nargin < 2 || isempty(config_path)
        config = ConfigManager();
        config_path = ''; % Load defaults without selecting them as the save destination.
    else
        config = ConfigManager(config_path);
        config_path = config.config_file;
    end
    [color_matrix, color_names] = config.get_color_matrix();
    saved_colors = color_matrix;

    if exist('GameState', 'class') == 8
        gameState = GameState();
    else
        gameState = struct();
    end
    gameState.available_colors = color_matrix;
    gameState.detected_objects = [];
    gameState.desired_configuration = [];
    gameState.images = struct();
    gameState.images.image_background = [];

    % Assign to base workspace for user debugging in MATLAB
    assignin('base', 'gameState', gameState);

    %% 2. HARDWARE / CAMERA INITIALIZATION
    cam = [];
    is_synthetic = false;
    background_real = false;
    if nargin < 3, board_controller = []; end

    if nargin >= 1 && ~isempty(cam_input)
        if ischar(cam_input) || isstring(cam_input)
            if strcmpi(cam_input, 'synthetic') || strcmpi(cam_input, 'mock')
                is_synthetic = true;
            else
                try
                    cam = webcam(char(cam_input));
                catch ME
                    warning('cv_tuner:CameraInit', 'Could not open camera "%s": %s. Using synthetic board.', cam_input, ME.message);
                    is_synthetic = true;
                end
            end
        elseif isobject(cam_input) || isstruct(cam_input)
            cam = cam_input;
        end
    else
        % Attempt Brio 100 first, then default webcam, fallback to synthetic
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

    % Acquire first frame
    if ~is_synthetic && ~isempty(cam)
        try
            firstFrame = capture_camera_frame(cam);
            background_real = true;
        catch ME
            warning('cv_tuner:CameraDrop', ...
                'Camera startup failed. Showing a synthetic placeholder while retrying the camera. %s', ME.message);
            firstFrame = generate_synthetic_board('background');
        end
    else
        is_synthetic = true;
        firstFrame = generate_synthetic_board('background');
    end

    gameState.images.image_background = firstFrame;
    [img_height, img_width, ~] = size(firstFrame);

    % Reference axis definition
    ref_point_1 = [img_width/2, img_height/2];
    ref_offset_deg = config.board_geometry.reference_axis_deg;
    ref_point_2 = ref_point_1 + (img_width/2) * [cosd(ref_offset_deg), -sind(ref_offset_deg)];

    % Internal state
    current_frame = firstFrame;
    current_objects = [];
    selected_idx = 0;
    detection_valid = false;
    observation_epoch = 0;
    detection_settings = {};
    detection_command_count = -1;
    motor_running = false;
    is_stream_paused = false;

    % Graphic overlay handles for ax_cv
    h_centroids = gobjects(0);
    h_selected_marker = gobjects(0);
    h_bbox = gobjects(0);
    h_labels = gobjects(0);

    %% 3. CREATE UI FIGURE & LAYOUT
    fig = uifigure('Name', 'Computer Vision Tuner', ...
        'Position', [60, 50, 1340, 780], ...
        'Color', [0.94, 0.94, 0.94], ...
        'Resize', 'on');

    % ---------------------------------------------------------------------
    % Panel 1: Live Camera Stream (Top-Left)
    % ---------------------------------------------------------------------
    pnl_live = uipanel(fig, ...
        'Title', 'Live Camera Stream (Reference Alignment)', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'Position', [20, 405, 450, 355]);

    ax_live = uiaxes(pnl_live, ...
        'Position', [10, 45, 430, 280]);
    ax_live.XTick = [];
    ax_live.YTick = [];
    ax_live.Toolbar.Visible = 'off';

    imgHandle_live = image(ax_live, firstFrame);
    axis(ax_live, 'image');

    % Reference axis overlays
    hold(ax_live, 'on');
    alignment = BoardAlignmentOverlay(ax_live, [img_height,img_width], config.board_geometry);
    hold(ax_live, 'off');

    btn_toggle_stream = uibutton(pnl_live, 'push', ...
        'Text', 'Pause Stream', ...
        'Position', [10, 10, 110, 28], ...
        'ButtonPushedFcn', @(~, ~) toggle_stream());

    if is_synthetic
        stream_mode_str = 'Synthetic stream';
    else
        stream_mode_str = 'Live camera stream';
    end
    lbl_stream_fps = uilabel(pnl_live, ...
        'Text', stream_mode_str, ...
        'Position', [130, 10, 130, 28]);
    uilabel(pnl_live,'Text','Ref (deg)', 'Position',[265,10,65,28]);
    num_reference = uieditfield(pnl_live,'numeric', 'Tag','referenceAngle', ...
        'Position',[335,10,95,28], 'Value',mod(ref_offset_deg,360), ...
        'ValueChangedFcn',@(~,~) on_reference_angle_changed());

    % ---------------------------------------------------------------------
    % Panel 2: Processed Detection View (Top-Center)
    % ---------------------------------------------------------------------
    pnl_cv = uipanel(fig, ...
        'Title', 'Current Frame & Detections (Interactive Overlays)', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'Position', [485, 405, 450, 355]);

    ax_cv = uiaxes(pnl_cv, ...
        'Position', [10, 45, 430, 280]);
    ax_cv.XTick = [];
    ax_cv.YTick = [];
    ax_cv.Toolbar.Visible = 'off';

    imgHandle_cv = image(ax_cv, firstFrame);
    axis(ax_cv, 'image');

    % Click callbacks on both image and axes
    imgHandle_cv.ButtonDownFcn = @(~, event) on_ax_clicked(event);
    ax_cv.ButtonDownFcn = @(~, event) on_ax_clicked(event);

    uilabel(pnl_cv, ...
        'Text', 'Tip: Click any centroid marker or colored washer mask to inspect object', ...
        'FontAngle', 'italic', ...
        'Position', [10, 10, 430, 28]);

    % ---------------------------------------------------------------------
    % Panel 3: Background Reference Frame (Bottom-Left)
    % ---------------------------------------------------------------------
    pnl_bg = uipanel(fig, ...
        'Title', 'Background Reference Frame', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'Position', [20, 35, 450, 355]);

    ax_bg = uiaxes(pnl_bg, ...
        'Position', [10, 50, 430, 280]);
    ax_bg.XTick = [];
    ax_bg.YTick = [];
    ax_bg.Toolbar.Visible = 'off';

    imgHandle_bg = image(ax_bg, firstFrame);
    axis(ax_bg, 'image');

    uibutton(pnl_bg, 'push', ...
        'Text', 'Capture Background', ...
        'FontWeight', 'bold', ...
        'Position', [10, 10, 180, 32], ...
        'ButtonPushedFcn', @(~, ~) on_capture_background());

    lbl_bg_status = uilabel(pnl_bg, ...
        'Text', sprintf('Background: Captured (%s)', char(datetime('now', 'Format', 'HH:mm:ss'))), ...
        'Position', [200, 10, 240, 32]);

    % ---------------------------------------------------------------------
    % Panel 4: Tuning Parameters & Actions (Bottom-Center)
    % ---------------------------------------------------------------------
    pnl_tuning = uipanel(fig, ...
        'Title', 'Tuning Parameters & Actions', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'Position', [485, 35, 450, 355]);

    uibutton(pnl_tuning, 'push', ...
        'Text', 'Read Image (Run CV Pipeline)', ...
        'FontSize', 13, 'FontWeight', 'bold', ...
        'BackgroundColor', [0.15, 0.50, 0.90], ...
        'FontColor', [1, 1, 1], ...
        'Position', [15, 290, 415, 38], ...
        'ButtonPushedFcn', @(~, ~) on_read_image());

    % Tuning edit fields
    uilabel(pnl_tuning, 'Text', 'Area Min (px²):', 'Position', [15, 250, 100, 22]);
    num_area_min = uieditfield(pnl_tuning, 'numeric', ...
        'Value', config.washer_qualification.area_min, 'Tag', 'areaMin', 'Position', [120, 250, 80, 22], ...
        'ValueChangedFcn', @(~, ~) on_tuning_param_changed());

    uilabel(pnl_tuning, 'Text', 'Area Max (px²):', 'Position', [225, 250, 100, 22]);
    num_area_max = uieditfield(pnl_tuning, 'numeric', ...
        'Value', config.washer_qualification.area_max, 'Tag', 'areaMax', 'Position', [330, 250, 80, 22], ...
        'ValueChangedFcn', @(~, ~) on_tuning_param_changed());

    uilabel(pnl_tuning, 'Text', 'Color Threshold:', 'Position', [15, 215, 100, 22]);
    num_color_thresh = uieditfield(pnl_tuning, 'numeric', ...
        'Value', config.washer_qualification.color_threshold, 'Tag', 'colorThreshold', 'Position', [120, 215, 80, 22], ...
        'ValueChangedFcn', @(~, ~) on_tuning_param_changed());

    uilabel(pnl_tuning, 'Text', 'IoU Threshold:', 'Position', [225, 215, 100, 22]);
    num_iou = uieditfield(pnl_tuning, 'numeric', ...
        'Value', config.cv_pipeline.iou_threshold, 'Tag', 'iouThreshold', 'Limits', [0, 1], 'Position', [330, 215, 80, 22], ...
        'ValueChangedFcn', @(~, ~) on_tuning_param_changed());

    % Motor alignment controls
    uilabel(pnl_tuning, 'Text', 'Motor Alignment (Simulink):', ...
        'FontWeight', 'bold', 'Position', [15, 175, 250, 22]);

    btn_move_motor = uibutton(pnl_tuning, 'push', ...
        'Enable', 'off', ...
        'Text', 'Move Motor to Selected Object Angle', ...
        'Position', [15, 142, 280, 30], ...
        'ButtonPushedFcn', @(~, ~) on_move_motor());

    lbl_motor_status = uilabel(pnl_tuning, 'Tag', 'motorStatus', ...
        'Text', 'Motor unavailable: fresh real background and detection required.', ...
        'Position', [15, 115, 415, 22]);

    lbl_pipe_summary = uilabel(pnl_tuning, ...
        'Text', 'Pipeline Status: Ready. Click "Read Image" to process frame.', ...
        'WordWrap', 'on', ...
        'Position', [15, 15, 415, 85]);

    % ---------------------------------------------------------------------
    % Panel 5: Detected Object Inspector (Right Sidebar)
    % ---------------------------------------------------------------------
    pnl_inspector = uipanel(fig, ...
        'Title', 'Detected Object Inspector', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'Position', [950, 35, 370, 725]);

    uilabel(pnl_inspector, 'Text', 'Select Detected Object:', ...
        'FontWeight', 'bold', 'Position', [15, 665, 200, 20]);

    dd_objects = uidropdown(pnl_inspector, ...
        'Items', {'No objects detected'}, ...
        'Value', 'No objects detected', ...
        'Position', [15, 635, 335, 28], ...
        'ValueChangedFcn', @(src, ~) on_dropdown_changed(src));

    uit_objects = uitable(pnl_inspector, ...
        'Position', [15, 480, 335, 145], ...
        'ColumnName', {'ID', 'Color', 'Area', 'Angle', 'Status'}, ...
        'ColumnWidth', {32, 68, 62, 58, 65}, ...
        'RowName', [], ...
        'CellSelectionCallback', @(~, event) on_table_selected(event));

    uilabel(pnl_inspector, 'Text', 'Detailed Calibration Metrics', ...
        'FontWeight', 'bold', 'FontSize', 11, ...
        'Position', [15, 445, 335, 22]);

    % Metric labels
    lbl_obj_id = uilabel(pnl_inspector, 'Text', 'Object: None', ...
        'FontSize', 12, 'FontWeight', 'bold', 'Position', [15, 418, 335, 22]);

    uilabel(pnl_inspector, 'Text', 'Area:', 'FontWeight', 'bold', 'Position', [15, 390, 105, 20]);
    lbl_area = uilabel(pnl_inspector, 'Text', '-', 'Position', [125, 390, 220, 20]);

    uilabel(pnl_inspector, 'Text', 'Centroid (X, Y):', 'FontWeight', 'bold', 'Position', [15, 362, 105, 20]);
    lbl_centroid = uilabel(pnl_inspector, 'Text', '-', 'Position', [125, 362, 220, 20]);

    uilabel(pnl_inspector, 'Text', 'Angle to Ref Axis:', 'FontWeight', 'bold', 'Position', [15, 334, 105, 20]);
    lbl_angle = uilabel(pnl_inspector, 'Text', '-', 'Position', [125, 334, 220, 20]);

    uilabel(pnl_inspector, 'Text', 'Bounding Box:', 'FontWeight', 'bold', 'Position', [15, 306, 105, 20]);
    lbl_bbox = uilabel(pnl_inspector, 'Text', '-', 'Position', [125, 306, 220, 20]);

    % Raw RGB + Preview Swatch
    uilabel(pnl_inspector, 'Text', 'Raw RGB Mean:', 'FontWeight', 'bold', 'Position', [15, 270, 105, 20]);
    lbl_raw_rgb = uilabel(pnl_inspector, 'Text', '-', 'Position', [125, 270, 160, 20]);
    swatch_raw = uipanel(pnl_inspector, ...
        'Position', [295, 268, 45, 22], ...
        'BorderType', 'line', ...
        'BackgroundColor', [0.85, 0.85, 0.85]);

    % Quantized Color + Preview Swatch
    uilabel(pnl_inspector, 'Text', 'Quantized Color:', 'FontWeight', 'bold', 'Position', [15, 235, 105, 20]);
    lbl_quant_color = uilabel(pnl_inspector, 'Text', '-', 'Position', [125, 235, 160, 20]);
    swatch_quant = uipanel(pnl_inspector, ...
        'Position', [295, 233, 45, 22], ...
        'BorderType', 'line', ...
        'BackgroundColor', [0.85, 0.85, 0.85]);

    % Quantization Distance (L1 RGB Distance)
    uilabel(pnl_inspector, 'Text', 'Color Distance:', 'FontWeight', 'bold', 'Position', [15, 200, 105, 20]);
    lbl_quant_dist = uilabel(pnl_inspector, 'Text', '-', 'Position', [125, 200, 220, 20]);

    % Tuning Filter Status Card
    pnl_status_card = uipanel(pnl_inspector, ...
        'Position', [15, 15, 335, 170], ...
        'BorderType', 'line', ...
        'BackgroundColor', [0.97, 0.97, 0.97]);

    lbl_status = uilabel(pnl_status_card, ...
        'Text', 'FILTER STATUS: N/A', ...
        'FontWeight', 'bold', 'FontSize', 12, ...
        'FontColor', [0.4, 0.4, 0.4], ...
        'Position', [10, 135, 310, 24]);

    lbl_area_check = uilabel(pnl_status_card, ...
        'Text', '• Area check: -', ...
        'Position', [10, 105, 310, 20]);

    lbl_color_check = uilabel(pnl_status_card, ...
        'Text', '• Color distance check: -', ...
        'Position', [10, 80, 310, 20]);

    lbl_overall_summary = uilabel(pnl_status_card, ...
        'Text', 'Click "Read Image" to detect objects and inspect calibration values.', ...
        'WordWrap', 'on', ...
        'FontAngle', 'italic', ...
        'Position', [10, 10, 310, 60]);

    % Footer status
    uilabel(fig, ...
        'Text', 'ECE 4950 Computer Vision Tuner | Ready', ...
        'FontAngle', 'italic', ...
        'Position', [20, 8, 900, 20]);

    % Open the color editor in a separate, reopenable window.
    color_popup = [];
    lbl_config_status = [];
    uibutton(pnl_tuning, 'push', 'Text', 'Colors / Save', 'Tag', 'openColors', ...
        'Position', [300, 142, 130, 30], ...
        'ButtonPushedFcn', @(~, ~) open_color_popup());

    %% 4. VIDEO STREAMING TIMER SETUP
    vidTimer = timer(...
        'ExecutionMode', 'fixedSpacing', ...
        'BusyMode', 'drop', ...
        'StartDelay', 0.5, ...
        'Period', 0.15, ...
        'TimerFcn', @(~, ~) update_live_stream());

    % Figure lifecycle management
    fig.CloseRequestFcn = @(~, ~) cleanup();

    update_motor_action();

    % Start timer
    try
        start(vidTimer);
    catch ME
        acquisition_failed();
        warning('cv_tuner:TimerStart', 'Failed to start video timer: %s', ME.message);
    end

    % Return figure handle if requested
    if nargout > 0
        varargout{1} = fig;
    end
    if nargout > 1
        varargout{2} = gameState;
    end

    %% 5. CALLBACKS & PIPELINE FUNCTIONS

    function on_reference_angle_changed()
        detection_valid = false;
        observation_epoch = observation_epoch + 1;
        update_motor_action();
        angle = num_reference.Value;
        if ~isscalar(angle) || ~isreal(angle) || ~isfinite(angle)
            num_reference.Value = mod(ref_offset_deg,360);
            return;
        end
        ref_offset_deg = mod(angle,360);
        num_reference.Value = ref_offset_deg;
        config.board_geometry.reference_axis_deg = ref_offset_deg;
        ref_point_2 = ref_point_1 + (img_width/2)*[cosd(ref_offset_deg),-sind(ref_offset_deg)];
        alignment.setAngle(ref_offset_deg);
        % Motor alignment consumes cached objects, so refresh those angles too.
        for k = 1:numel(current_objects)
            current_objects(k).angle = mod(image_processing.calculate_angle( ...
                ref_point_2,ref_point_1,[current_objects(k).x,current_objects(k).y]),360);
        end
        gameState.detected_objects = current_objects;
        refresh_object_list();
        update_inspector();
    end

    function open_color_popup()
        if ~isempty(color_popup) && isvalid(color_popup)
            figure(color_popup);
            return;
        end
        color_popup = uifigure('Name', 'Canonical Colors and Config', ...
            'Tag', 'cvTunerColors', 'Position', [100, 100, 305, 360]);
        color_data = [reshape(color_names, [], 1), num2cell(saved_colors)];
        uitable(color_popup, 'Tag', 'canonicalColors', ...
            'Position', [10, 80, 285, 265], 'Data', color_data, ...
            'ColumnName', {'Color', 'R', 'G', 'B'}, ...
            'ColumnEditable', [false true true true], ...
            'ColumnWidth', {90, 55, 55, 55}, 'RowName', [], ...
            'CellEditCallback', @(src, event) on_colors_changed(src, event));
        uibutton(color_popup, 'push', 'Text', 'Save Config', 'Tag', 'saveConfig', ...
            'Position', [10, 45, 120, 28], ...
            'ButtonPushedFcn', @(~, ~) on_save_config());
        lbl_config_status = uilabel(color_popup, 'Tag', 'configStatus', ...
            'Text', 'RGB values: integers 0-255', 'WordWrap', 'on', ...
            'Position', [10, 5, 285, 35]);
    end

    function on_colors_changed(src, ~)
        detection_valid = false;
        observation_epoch = observation_epoch + 1;
        update_motor_action();
        try
            values = cell2mat(src.Data(:, 2:4));
            if ~isnumeric(values) || ~isreal(values) || any(~isfinite(values(:))) || ...
                    any(values(:) < 0 | values(:) > 255 | values(:) ~= fix(values(:)))
                error('cv_tuner:InvalidRGB', 'RGB values must be integers from 0 to 255.');
            end
            saved_colors = values;
            gameState.available_colors = values;
            assignin('base', 'gameState', gameState);
            lbl_config_status.Text = 'Colors updated for the next read.';
        catch
            src.Data(:, 2:4) = num2cell(saved_colors);
            lbl_config_status.Text = 'RGB values must be integers from 0 to 255.';
        end
    end

    function on_save_config()
        temporary_path = '';
        try
            if num_area_min.Value > num_area_max.Value || num_area_min.Value < 0 || ...
                    num_color_thresh.Value < 0
                error('cv_tuner:InvalidThreshold', 'Check area bounds and color threshold.');
            end
            if isempty(config_path)
                data = config.raw_data;
                app_dir = fullfile(fileparts(mfilename('fullpath')), 'configs', 'app');
                target_path = [tempname(app_dir), '.json'];
            else
                target_path = config_path;
                data = jsondecode(fileread(target_path));
            end
            if ~isfield(data, 'canonical_colors'), data.canonical_colors = struct(); end
            if ~isfield(data, 'washer_qualification'), data.washer_qualification = struct(); end
            if ~isfield(data, 'cv_pipeline'), data.cv_pipeline = struct(); end
            if ~isfield(data, 'board_geometry'), data.board_geometry = struct(); end
            data.board_geometry.reference_axis_deg = config.board_geometry.reference_axis_deg;
            % These operator-only options are not edited by the tuner.
            if ~isfield(data, 'app_ui'), data.app_ui = config.app_ui; end
            for color_idx = 1:numel(color_names)
                data.canonical_colors.(color_names{color_idx}) = saved_colors(color_idx, :);
            end
            data.washer_qualification.area_min = num_area_min.Value;
            data.washer_qualification.area_max = num_area_max.Value;
            data.washer_qualification.color_threshold = num_color_thresh.Value;
            data.cv_pipeline.iou_threshold = num_iou.Value;
            json_text = jsonencode(data, 'PrettyPrint', true);
            target_dir = fileparts(target_path);
            if isempty(target_dir), target_dir = pwd; end
            temporary_path = [tempname(target_dir), '.json'];
            [fid, message] = fopen(temporary_path, 'w');
            if fid < 0, error('cv_tuner:SaveFailed', '%s', message); end
            file_cleanup = onCleanup(@() fclose(fid));
            bytes = unicode2native(json_text, 'UTF-8');
            count = fwrite(fid, bytes, 'uint8');
            if count ~= numel(bytes), error('cv_tuner:SaveFailed', 'Incomplete config write.'); end
            clear file_cleanup;
            [ok, message] = movefile(temporary_path, target_path, 'f');
            if ~ok, error('cv_tuner:SaveFailed', '%s', message); end
            temporary_path = '';
            config_path = target_path;
            lbl_config_status.Text = sprintf('Saved: %s', target_path);
        catch ME
            if ~isempty(temporary_path) && isfile(temporary_path), delete(temporary_path); end
            lbl_config_status.Text = sprintf('Save failed: %s', ME.message);
            warning('cv_tuner:SaveFailed', '%s', ME.message);
        end
    end

    % ---------------------------------------------------------------------
    % Update Live Stream (Timer Callback)
    % ---------------------------------------------------------------------
    function update_live_stream()
        if ~isvalid(fig) || ~isvalid(imgHandle_live), return; end
        % Refresh stale readiness even while paused; preserve terminal status text.
        if strcmp(btn_move_motor.Enable,'on') && ~isempty(motor_unavailable_reason())
            update_motor_action();
        end
        if is_stream_paused, return; end
        try
            live_frame = get_active_frame('live');
            imgHandle_live.CData = live_frame;
            drawnow limitrate;
        catch
            acquisition_failed();
        end
    end

    % ---------------------------------------------------------------------
    % Toggle Live Stream
    % ---------------------------------------------------------------------
    function toggle_stream()
        is_stream_paused = ~is_stream_paused;
        if is_stream_paused
            btn_toggle_stream.Text = 'Resume Stream';
            lbl_stream_fps.Text = 'Stream: Paused';
        else
            btn_toggle_stream.Text = 'Pause Stream';
            lbl_stream_fps.Text = stream_mode_str;
        end
    end

    % ---------------------------------------------------------------------
    % Capture Background
    % ---------------------------------------------------------------------
    function on_capture_background()
        if motor_running, update_motor_action(); return; end
        detection_valid = false;
        background_real = false;
        observation_epoch = observation_epoch + 1;
        update_motor_action();
        capture_epoch = observation_epoch;
        try
            [frame, frame_real] = get_active_frame('background');
            background_real = frame_real && capture_epoch == observation_epoch;
            gameState.images.image_background = frame;
            imgHandle_bg.CData = frame;
            time_str = char(datetime('now', 'Format', 'HH:mm:ss'));
            lbl_bg_status.Text = sprintf('Background: Captured (%s)', time_str);
            assignin('base', 'gameState', gameState);
        catch ME
            acquisition_failed();
            warning('Capture Background error: %s', ME.message);
        end
    end

    % ---------------------------------------------------------------------
    % Read Image & Run Computer Vision Pipeline
    % ---------------------------------------------------------------------
    function on_read_image()
        if motor_running, update_motor_action(); return; end
        detection_valid = false;
        observation_epoch = observation_epoch + 1;
        update_motor_action();
        read_epoch = observation_epoch;
        read_settings = calibration_signature();
        detection_command_count = -1;
        if isa(board_controller,'BoardController') && isscalar(board_controller) && isvalid(board_controller)
            detection_command_count = numel(board_controller.command_log);
        end
        try
            % Provenance belongs to this acquisition, never the stream frame.
            [frame, frame_real] = get_active_frame('objects');
            current_frame = frame;
            gameState.images.image_current = frame;

            % Validate background frame exists
            if isempty(gameState.images.image_background)
                on_capture_background();
            end
            bg = gameState.images.image_background;

            % Execute object detection workflow
            iou_thresh = num_iou.Value;
            pipeline_options = config.cv_pipeline;
            pipeline_options.iou_threshold = iou_thresh;
            [objects, images] = image_processing.get_objects_from_image(bg, frame, pipeline_options);

            % Ensure fields (pixel_idx, bbox) exist across versions
            [H_f, W_f, ~] = size(frame);
            objects = ensure_object_fields(objects, images, H_f, W_f);

            % Process color quantization and angles
            if ~isempty(objects)
                for i = 1:length(objects)
                    % Quantize color
                    [min_val, color_quant] = image_processing.quantize_object_color(...
                        objects(i).rgb_mean, gameState.available_colors);
                    objects(i).min_val = min_val;
                    objects(i).color_quant = color_quant;

                    % Match color name
                    [is_m, min_c_idx] = ismember(color_quant, gameState.available_colors, 'rows');
                    if is_m && min_c_idx <= length(color_names)
                        objects(i).color_name = color_names{min_c_idx};
                    else
                        objects(i).color_name = 'Custom';
                    end

                    % Angle relative to reference axis
                    ang = mod(image_processing.calculate_angle(ref_point_2, ref_point_1, [objects(i).x, objects(i).y]), 360);
                    objects(i).angle = ang;
                end
            end

            current_objects = objects;
            gameState.detected_objects = objects;
            gameState.images = images;
            assignin('base', 'gameState', gameState);

            % Refresh object dropdown and table
            refresh_object_list();

            % Auto-select first object if any detected
            if ~isempty(current_objects)
                selected_idx = 1;
            else
                selected_idx = 0;
            end

            % Render detection overlays (masks + centroids)
            render_cv_overlays();

            detection_valid = frame_real && background_real && read_epoch == observation_epoch;
            detection_settings = read_settings;
            % Update inspector metrics
            update_inspector();

            % Update summary
            time_str = char(datetime('now', 'Format', 'HH:mm:ss'));
            lbl_pipe_summary.Text = sprintf('Pipeline executed at %s: Found %d object(s). Select an object to inspect calibration metrics.', ...
                time_str, length(current_objects));

        catch ME
            acquisition_failed();
            err_msg = sprintf('Pipeline error: %s', ME.message);
            lbl_pipe_summary.Text = err_msg;
            warning('cv_tuner:ReadImage', '%s', err_msg);
        end
    end

    % ---------------------------------------------------------------------
    % Render Overlays on Processed Image (ax_cv)
    % ---------------------------------------------------------------------
    function render_cv_overlays()
        if ~isvalid(ax_cv), return; end

        % Clear previous vector handles
        delete(h_centroids(isgraphics(h_centroids)));
        delete(h_selected_marker(isgraphics(h_selected_marker)));
        delete(h_bbox(isgraphics(h_bbox)));
        delete(h_labels(isgraphics(h_labels)));
        h_centroids = gobjects(0);
        h_selected_marker = gobjects(0);
        h_bbox = gobjects(0);
        h_labels = gobjects(0);

        overlay_frame = current_frame;
        alpha = 0.45; % Alpha blend factor for color masks

        num_objs = length(current_objects);
        if num_objs > 0
            % 1. Alpha blend color-matched masks
            for i = 1:num_objs
                obj = current_objects(i);
                c_quant = double(obj.color_quant);

                if isfield(obj, 'pixel_idx') && ~isempty(obj.pixel_idx)
                    p_idx = obj.pixel_idx;
                    for ch = 1:3
                        slice = double(overlay_frame(:,:,ch));
                        slice(p_idx) = (1 - alpha) * slice(p_idx) + alpha * c_quant(ch);
                        overlay_frame(:,:,ch) = uint8(slice);
                    end
                end
            end
        end

        % Update image CData
        imgHandle_cv.CData = overlay_frame;

        if num_objs == 0
            return;
        end

        hold(ax_cv, 'on');

        % Preallocate graphics arrays
        h_centroids = gobjects(1, num_objs);
        h_labels = gobjects(1, num_objs);

        % 2. Plot centroid markers & text labels
        for i = 1:num_objs
            obj = current_objects(i);
            col_rgb = obj.color_quant / 255;

            hc = plot(ax_cv, obj.x, obj.y, 'o', ...
                'MarkerSize', 9, ...
                'MarkerFaceColor', col_rgb, ...
                'MarkerEdgeColor', [1, 1, 1], ...
                'LineWidth', 1.5, ...
                'ButtonDownFcn', @(~, ~) select_object_by_index(i));
            h_centroids(i) = hc;

            hl = text(ax_cv, obj.x + 8, obj.y - 8, sprintf('#%d', i), ...
                'Color', [1, 1, 1], ...
                'FontSize', 10, ...
                'FontWeight', 'bold', ...
                'BackgroundColor', [0, 0, 0, 0.5], ...
                'Margin', 1, ...
                'ButtonDownFcn', @(~, ~) select_object_by_index(i));
            h_labels(i) = hl;
        end

        % 3. Highlight selected object
        if selected_idx >= 1 && selected_idx <= num_objs
            sel_obj = current_objects(selected_idx);
            sel_col = sel_obj.color_quant / 255;

            % Highlight star marker
            h_selected_marker = plot(ax_cv, sel_obj.x, sel_obj.y, 'p', ...
                'MarkerSize', 18, ...
                'MarkerFaceColor', sel_col, ...
                'MarkerEdgeColor', [1, 0.9, 0], ...
                'LineWidth', 2.5, ...
                'ButtonDownFcn', @(~, ~) select_object_by_index(selected_idx));

            % Bounding box outline
            if isfield(sel_obj, 'bbox') && ~isempty(sel_obj.bbox)
                h_bbox = rectangle(ax_cv, ...
                    'Position', sel_obj.bbox, ...
                    'EdgeColor', [1, 0.9, 0], ...
                    'LineWidth', 2, ...
                    'LineStyle', '--');
            end
        end

        hold(ax_cv, 'off');
    end

    % ---------------------------------------------------------------------
    % Refresh Object Dropdown and Table
    % ---------------------------------------------------------------------
    function refresh_object_list()
        num_objs = length(current_objects);
        if num_objs == 0
            dd_objects.Items = {'No objects detected'};
            dd_objects.Value = 'No objects detected';
            uit_objects.Data = cell(0, 5);
            return;
        end

        items = cell(1, num_objs);
        table_data = cell(num_objs, 5);

        for i = 1:num_objs
            obj = current_objects(i);
            is_pass = evaluate_filter_pass(obj);
            if is_pass
                status_str = 'PASS';
            else
                status_str = 'FAIL';
            end

            items{i} = sprintf('Object #%d: %s (Area: %d, Ang: %.1f°)', ...
                i, obj.color_name, round(obj.area), obj.angle);

            table_data{i, 1} = i;
            table_data{i, 2} = obj.color_name;
            table_data{i, 3} = round(obj.area);
            table_data{i, 4} = sprintf('%.1f°', obj.angle);
            table_data{i, 5} = status_str;
        end

        dd_objects.Items = items;
        if selected_idx >= 1 && selected_idx <= num_objs
            dd_objects.Value = items{selected_idx};
        else
            dd_objects.Value = items{1};
        end
        uit_objects.Data = table_data;
    end

    % ---------------------------------------------------------------------
    % Object Selection Handler
    % ---------------------------------------------------------------------
    function select_object_by_index(idx)
        if idx < 1 || idx > length(current_objects)
            return;
        end
        selected_idx = idx;
        if length(dd_objects.Items) >= idx
            dd_objects.Value = dd_objects.Items{idx};
        end
        render_cv_overlays();
        update_inspector();
    end

    % ---------------------------------------------------------------------
    % Dropdown Selection Callback
    % ---------------------------------------------------------------------
    function on_dropdown_changed(src)
        val = src.Value;
        if strcmp(val, 'No objects detected') || isempty(current_objects)
            selected_idx = 0;
            update_inspector();
            return;
        end
        match_idx = find(strcmp(src.Items, val), 1);
        if ~isempty(match_idx)
            select_object_by_index(match_idx);
        end
    end

    % ---------------------------------------------------------------------
    % Table Selection Callback
    % ---------------------------------------------------------------------
    function on_table_selected(event)
        if isempty(event.Indices), return; end
        row = event.Indices(1, 1);
        select_object_by_index(row);
    end

    % ---------------------------------------------------------------------
    % Axes / Image Click Handler (Click Mask or Centroid)
    % ---------------------------------------------------------------------
    function on_ax_clicked(event)
        if isempty(current_objects), return; end
        pt = event.IntersectionPoint;
        click_x = pt(1);
        click_y = pt(2);

        [H_f, ~, ~] = size(current_frame);
        click_linear = round(click_y) + (round(click_x) - 1) * H_f;

        % 1. Check if click lies directly inside an object's pixel mask
        for i = 1:length(current_objects)
            if isfield(current_objects(i), 'pixel_idx') && ...
                    ismember(click_linear, current_objects(i).pixel_idx)
                select_object_by_index(i);
                return;
            end
        end

        % 2. Fallback: Find closest centroid within 60 px
        all_x = [current_objects.x];
        all_y = [current_objects.y];
        dists = hypot(all_x - click_x, all_y - click_y);
        [min_d, min_i] = min(dists);

        if min_d <= 60
            select_object_by_index(min_i);
        end
    end

    % ---------------------------------------------------------------------
    % Tuning Parameter Change Handler
    % ---------------------------------------------------------------------
    function on_tuning_param_changed()
        detection_valid = false;
        observation_epoch = observation_epoch + 1;
        update_motor_action();
        refresh_object_list();
        update_inspector();
    end

    % ---------------------------------------------------------------------
    % Evaluate Filter Pass/Fail
    % ---------------------------------------------------------------------
    function is_pass = evaluate_filter_pass(obj)
        a_min = num_area_min.Value;
        a_max = num_area_max.Value;
        c_thresh = num_color_thresh.Value;

        area_ok = (obj.area >= a_min && obj.area <= a_max);
        color_ok = (obj.min_val <= c_thresh);
        is_pass = area_ok && color_ok;
    end

    % ---------------------------------------------------------------------
    % Update Inspector Panel with Detailed Calibration Values
    % ---------------------------------------------------------------------
    function update_inspector()
        update_motor_action();
        num_objs = length(current_objects);
        if selected_idx < 1 || selected_idx > num_objs
            % Clear inspector
            lbl_obj_id.Text = 'Object: None';
            lbl_area.Text = '-';
            lbl_centroid.Text = '-';
            lbl_angle.Text = '-';
            lbl_bbox.Text = '-';
            lbl_raw_rgb.Text = '-';
            swatch_raw.BackgroundColor = [0.85, 0.85, 0.85];
            lbl_quant_color.Text = '-';
            swatch_quant.BackgroundColor = [0.85, 0.85, 0.85];
            lbl_quant_dist.Text = '-';
            lbl_status.Text = 'FILTER STATUS: N/A';
            lbl_status.FontColor = [0.4, 0.4, 0.4];
            lbl_area_check.Text = '• Area check: -';
            lbl_color_check.Text = '• Color distance check: -';
            lbl_overall_summary.Text = 'No object selected. Run pipeline or select a detected object.';
            return;
        end

        obj = current_objects(selected_idx);

        % Object ID
        lbl_obj_id.Text = sprintf('Object #%d of %d (%s)', selected_idx, num_objs, obj.color_name);

        % Area
        lbl_area.Text = sprintf('%.0f px²', obj.area);

        % Centroid
        lbl_centroid.Text = sprintf('X: %.1f,  Y: %.1f px', obj.x, obj.y);

        % Angle
        lbl_angle.Text = sprintf('%.2f° (w.r.t. reference axis)', obj.angle);

        % Bounding Box
        if isfield(obj, 'bbox') && ~isempty(obj.bbox)
            lbl_bbox.Text = sprintf('[X: %.1f, Y: %.1f, W: %.1f, H: %.1f]', ...
                obj.bbox(1), obj.bbox(2), obj.bbox(3), obj.bbox(4));
        else
            lbl_bbox.Text = 'N/A';
        end

        % Raw RGB Mean + Swatch
        lbl_raw_rgb.Text = sprintf('[%.1f, %.1f, %.1f]', ...
            obj.rgb_mean(1), obj.rgb_mean(2), obj.rgb_mean(3));
        swatch_raw.BackgroundColor = min(max(obj.rgb_mean / 255, 0), 1);

        % Quantized Color + Swatch
        lbl_quant_color.Text = sprintf('%s  [%d, %d, %d]', ...
            obj.color_name, obj.color_quant(1), obj.color_quant(2), obj.color_quant(3));
        swatch_quant.BackgroundColor = obj.color_quant / 255;

        % Quantization Distance (L1 RGB distance)
        lbl_quant_dist.Text = sprintf('%.1f (L1 RGB Distance)', obj.min_val);

        % Filter Pass / Fail
        a_min = num_area_min.Value;
        a_max = num_area_max.Value;
        c_thresh = num_color_thresh.Value;

        area_ok = (obj.area >= a_min && obj.area <= a_max);
        color_ok = (obj.min_val <= c_thresh);

        if area_ok
            lbl_area_check.Text = sprintf('• Area Check: PASS (%.0f in [%d, %d])', obj.area, a_min, a_max);
            lbl_area_check.FontColor = [0, 0.5, 0];
        else
            lbl_area_check.Text = sprintf('• Area Check: FAIL (%.0f not in [%d, %d])', obj.area, a_min, a_max);
            lbl_area_check.FontColor = [0.8, 0.1, 0.1];
        end

        if color_ok
            lbl_color_check.Text = sprintf('• Color Dist Check: PASS (%.1f <= %d)', obj.min_val, c_thresh);
            lbl_color_check.FontColor = [0, 0.5, 0];
        else
            lbl_color_check.Text = sprintf('• Color Dist Check: FAIL (%.1f > %d)', obj.min_val, c_thresh);
            lbl_color_check.FontColor = [0.8, 0.1, 0.1];
        end

        if area_ok && color_ok
            lbl_status.Text = 'FILTER STATUS: PASS (Valid Target)';
            lbl_status.FontColor = [0, 0.6, 0.1];
            lbl_overall_summary.Text = sprintf('Object #%d meets both area [%d, %d] and color distance (<= %d) thresholds.', ...
                selected_idx, a_min, a_max, c_thresh);
        else
            lbl_status.Text = 'FILTER STATUS: FAIL (Threshold Exceeded)';
            lbl_status.FontColor = [0.85, 0.1, 0.1];
            lbl_overall_summary.Text = sprintf('Object #%d fails active calibration bounds. Adjust thresholds or recalibrate camera.', ...
                selected_idx);
        end
    end

    % ---------------------------------------------------------------------
    % Motor Alignment Action (Simulink Integration)
    % ---------------------------------------------------------------------
    function on_move_motor()
        % Enablement is advisory; direct callbacks must repeat authorization.
        if ~isempty(motor_unavailable_reason())
            update_motor_action();
            return;
        end
        target_angle = current_objects(selected_idx).angle;
        detection_valid = false;
        observation_epoch = observation_epoch + 1;
        motor_running = true;
        update_motor_action();
        try
            board_controller.rotate_board(-target_angle);
            if isvalid(fig)
                lbl_motor_status.Text = 'Motor completed: Read Image again before another move.';
                lbl_motor_status.FontColor = [0, 0.55, 0.1];
            end
        catch ME
            background_real = false;
            if isvalid(fig)
                lbl_motor_status.Text = sprintf('Motor failed: %s', ME.message);
                lbl_motor_status.FontColor = [0.75, 0.2, 0.2];
            end
        end
        % Frames acquired during settling must never authorize the next command.
        detection_valid = false;
        observation_epoch = observation_epoch + 1;
        % Failed commands require recapture; successful motion consumes detection only.
        motor_running = false;
        if isvalid(fig), btn_move_motor.Enable = 'off'; end
    end

    function reason = motor_unavailable_reason()
        reason = '';
        if motor_running
            reason = 'command settling';
        elseif ~isa(board_controller,'BoardController') || ~isscalar(board_controller) || ...
                ~isvalid(board_controller) || board_controller.is_simulation
            reason = 'supply an existing live BoardController as the third argument';
        elseif is_synthetic || ~background_real
            reason = 'capture a real background, then Read Image';
        elseif ~detection_valid || ~isequaln(detection_settings,calibration_signature())
            reason = 'fresh real Read Image required';
        elseif detection_command_count ~= numel(board_controller.command_log)
            reason = 'controller moved since detection; Read Image again';
        elseif isempty(current_objects) || ~isscalar(selected_idx) || ...
                selected_idx < 1 || selected_idx > numel(current_objects) || selected_idx ~= fix(selected_idx)
            reason = 'select a qualified object';
        else
            target_obj = current_objects(selected_idx);
            values = {target_obj.angle,target_obj.area,target_obj.min_val};
            for j = 1:numel(values)
                value = values{j};
                if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ~isfinite(value)
                    reason = 'selected object has invalid angle or qualification';
                    return;
                end
            end
            if ~evaluate_filter_pass(target_obj)
                reason = 'selected object does not pass current qualification';
            end
        end
    end

    function update_motor_action()
        if ~isvalid(fig), return; end
        reason = motor_unavailable_reason();
        if isempty(reason)
            btn_move_motor.Enable = 'on';
            lbl_motor_status.Text = 'Motor ready: qualified real observation selected.';
        else
            btn_move_motor.Enable = 'off';
            lbl_motor_status.Text = ['Motor unavailable: ', reason];
        end
    end

    function signature = calibration_signature()
        signature = {num_area_min.Value,num_area_max.Value,num_color_thresh.Value, ...
            num_iou.Value,ref_offset_deg,num_reference.Value,gameState.available_colors};
    end

    function acquisition_failed()
        detection_valid = false;
        background_real = false;
        observation_epoch = observation_epoch + 1;
        update_motor_action();
    end

    % ---------------------------------------------------------------------
    % Frame Acquisition Helper (Hardware or Synthetic)
    % ---------------------------------------------------------------------
    function [frame, frame_real] = get_active_frame(mode)
        frame_real = false;
        if ~is_synthetic && ~isempty(cam)
            try
                frame = capture_camera_frame(cam, [img_height, img_width, 3]);
                frame_real = true;
                return;
            catch ME
                acquisition_failed();
                warning('cv_tuner:CameraDrop','Camera stream drop: %s. Using synthetic board.', ME.message);
            end
        end
        frame = generate_synthetic_board(mode);
    end

    % ---------------------------------------------------------------------
    % Synthetic Gameboard Generator (Offline & Headless Testing)
    % ---------------------------------------------------------------------
    function frame = generate_synthetic_board(mode)
        persistent sim_step;
        if isempty(sim_step), sim_step = 0; end

        H = 480; W = 640;
        frame = uint8(220 * ones(H, W, 3));

        cx = W / 2; cy = H / 2; R = 185;
        [xx, yy] = meshgrid(1:W, 1:H);
        dist_sq = (xx - cx).^2 + (yy - cy).^2;
        board_mask = dist_sq <= R^2;
        border_mask = dist_sq <= R^2 & dist_sq >= (R - 3)^2;

        for c = 1:3
            slice = frame(:,:,c);
            slice(board_mask) = 205;
            slice(border_mask) = 90;
            frame(:,:,c) = slice;
        end

        % Clean background mode has no washers
        if strcmp(mode, 'background')
            return;
        end

        % Washer definitions
        sim_colors = [
            160,  50,  35;   % Red
            100, 150, 140;   % Green
             65,  100, 140;   % Blue
            190, 160,  80;   % Yellow
             15,  15,  15    % Black
        ];
        base_angles = [0, 60, 120, 180, 240];

        if strcmp(mode, 'live')
            sim_step = sim_step + 1;
            rot = sin(sim_step * 0.1) * 2;
        else
            rot = 0;
        end

        r_pos = 110;
        washer_r = 40;
        inner_hole_r = 14;

        for k = 1:size(sim_colors, 1)
            ang = base_angles(k) + rot;
            wx = cx + r_pos * cosd(ang);
            wy = cy + r_pos * sind(ang);
            w_dist_sq = (xx - wx).^2 + (yy - wy).^2;
            w_mask = w_dist_sq <= washer_r^2;
            hole_mask = w_dist_sq <= inner_hole_r^2;
            border_w = w_dist_sq <= washer_r^2 & w_dist_sq >= (washer_r - 2)^2;

            for c = 1:3
                slice = frame(:,:,c);
                slice(w_mask) = sim_colors(k, c);
                slice(hole_mask) = 205;
                slice(border_w) = max(0, sim_colors(k, c) - 40);
                frame(:,:,c) = slice;
            end
        end
    end

    % ---------------------------------------------------------------------
    % Ensure Object Fields (Cross-version fallback for pixel_idx & bbox)
    % ---------------------------------------------------------------------
    function objs = ensure_object_fields(objs, images, H, W)
        if isempty(objs), return; end

        needs_idx = ~isfield(objs, 'pixel_idx') || isempty(objs(1).pixel_idx);
        needs_bbox = ~isfield(objs, 'bbox') || isempty(objs(1).bbox);

        if needs_idx || needs_bbox
            bin_img = [];
            if isfield(images, 'image_dilation') && ~isempty(images.image_dilation)
                bin_img = images.image_dilation;
            elseif isfield(images, 'image_binary') && ~isempty(images.image_binary)
                bin_img = images.image_binary;
            end

            if ~isempty(bin_img)
                cc = bwconncomp(bin_img);
                st = regionprops(cc, 'Centroid', 'BoundingBox', 'PixelIdxList');

                for k = 1:length(objs)
                    if ~isempty(st)
                        dists = arrayfun(@(s) hypot(s.Centroid(1) - objs(k).x, s.Centroid(2) - objs(k).y), st);
                        [min_d, match_idx] = min(dists);
                    else
                        min_d = inf;
                    end

                    if min_d < 20
                        if needs_idx, objs(k).pixel_idx = st(match_idx).PixelIdxList; end
                        if needs_bbox, objs(k).bbox = st(match_idx).BoundingBox; end
                    else
                        r = sqrt(objs(k).area / pi);
                        if needs_bbox
                            objs(k).bbox = [objs(k).x - r, objs(k).y - r, 2*r, 2*r];
                        end
                        if needs_idx
                            [xx, yy] = meshgrid(1:W, 1:H);
                            mask = (xx - objs(k).x).^2 + (yy - objs(k).y).^2 <= r^2;
                            objs(k).pixel_idx = find(mask);
                        end
                    end
                end
            else
                for k = 1:length(objs)
                    r = sqrt(objs(k).area / pi);
                    if needs_bbox
                        objs(k).bbox = [objs(k).x - r, objs(k).y - r, 2*r, 2*r];
                    end
                    if needs_idx
                        [xx, yy] = meshgrid(1:W, 1:H);
                        mask = (xx - objs(k).x).^2 + (yy - objs(k).y).^2 <= r^2;
                        objs(k).pixel_idx = find(mask);
                    end
                end
            end
        end
    end

    % ---------------------------------------------------------------------
    % Clean Lifecycle Management
    % ---------------------------------------------------------------------
    function cleanup()
        if ~isempty(color_popup) && isvalid(color_popup)
            delete(color_popup);
        end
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

end

function frame = capture_camera_frame(camera, expected_size)
    if isobject(camera)
        frame = snapshot(camera);
    elseif isstruct(camera) && isscalar(camera) && isfield(camera, 'snapshot') && ...
            isa(camera.snapshot, 'function_handle')
        frame = camera.snapshot();
    else
        error('cv_tuner:CameraUnavailable', 'Unsupported camera interface.');
    end

    validateattributes(frame, {'numeric'}, {'real', 'finite', 'nonempty'});
    assert(ndims(frame) == 3 && size(frame, 3) == 3, 'Camera returned an invalid RGB frame.');
    if nargin > 1 && ~isequal(size(frame), expected_size)
        error('cv_tuner:ResolutionChanged', 'Camera resolution changed; restart the tuner to recalibrate.');
    end
end
