function varargout = app()
% =========================================================================
% ECE 4950 - Final Design Application
% Angle Degree and Color Selection UI Table
% =========================================================================

% Housekeeping: close any existing instance of this figure
delete(findall(groot, 'Type', 'figure', 'Name', 'Angle and Color Selection Table'));
close all
clc

%% 1. INITIAL DATA CONFIGURATION
% Define initial list of colors with their reference RGB values
color_definitions = {
    'Red',    [160, 50, 35];
    'Green',  [100, 150, 140];
    'Blue',   [30, 50, 110];
    'Yellow', [190, 160, 80];
    'Black',  [0, 0, 0];
    'White',  [255, 255, 255]
};

init_color_names  = color_definitions(:, 1)';
init_color_values = color_definitions(:, 2)';

% Define initial list of available angle degrees
init_angle_degrees = [0, 45, 90, 135, 180, 225, 270, 315];

% Current available options (dynamic tracking)
available_angles = init_angle_degrees;
available_color_names = init_color_names;

% Initialize GameState if available
if exist('GameState', 'class') == 8
    gameState = GameState();
else
    gameState = struct();
end
gameState.available_positions = available_angles;
gameState.available_colors = cell2mat(init_color_values');
gameState.desired_configuration = [];
assignin('base', 'gameState', gameState);

%% 2. CREATE UI FIGURE
fig = uifigure('Name', 'Angle and Color Selection Table', ...
    'Position', [100, 100, 820, 460], ...
    'Resize', 'on');

% Main layout panels
panel_select = uipanel(fig, ...
    'Title', 'Select Angle & Color', ...
    'FontWeight', 'bold', ...
    'FontSize', 12, ...
    'Position', [20, 20, 330, 420]);

panel_table = uipanel(fig, ...
    'Title', 'Selected Configurations', ...
    'FontWeight', 'bold', ...
    'FontSize', 12, ...
    'Position', [370, 20, 430, 420]);

%% 3. SELECTION CONTROLS (LEFT PANEL)

% Angle dropdown label
uilabel(panel_select, ...
    'Text', 'Angle Degree (°):', ...
    'FontWeight', 'bold', ...
    'Position', [20, 345, 130, 22]);

% Angle dropdown
angle_items = arrayfun(@(a) sprintf('%d°', a), available_angles, 'UniformOutput', false);
dd_angle = uidropdown(panel_select, ...
    'Items', angle_items, ...
    'Value', angle_items{1}, ...
    'Position', [20, 315, 170, 28]);

% Color dropdown label
uilabel(panel_select, ...
    'Text', 'Color:', ...
    'FontWeight', 'bold', ...
    'Position', [20, 265, 130, 22]);

% Color dropdown
dd_color = uidropdown(panel_select, ...
    'Items', available_color_names, ...
    'Value', available_color_names{1}, ...
    'Position', [20, 235, 170, 28]);

% Visual color preview swatch
lbl_swatch_title = uilabel(panel_select, ...
    'Text', 'Preview:', ...
    'Position', [205, 265, 60, 22]);

swatch = uipanel(panel_select, ...
    'Position', [205, 235, 60, 28], ...
    'BorderType', 'line', ...
    'BackgroundColor', init_color_values{1} / 255);

% Update preview when color selection changes
dd_color.ValueChangedFcn = @(src, event) update_color_swatch(src, swatch);

% Add button
btn_add = uibutton(panel_select, 'push', ...
    'Text', 'Add to Table', ...
    'FontWeight', 'bold', ...
    'Position', [20, 160, 280, 36]);

% Status/notification label
lbl_status = uilabel(panel_select, ...
    'Text', 'Select an angle and a color, then click "Add to Table".', ...
    'WordWrap', 'on', ...
    'FontColor', [0.2 0.2 0.2], ...
    'Position', [20, 60, 280, 80]);

% Reset button
btn_reset = uibutton(panel_select, 'push', ...
    'Text', 'Reset All Options', ...
    'Position', [20, 20, 280, 30]);

%% 4. TABLE CONTROLS (RIGHT PANEL)

% Configuration Table
col_names = {'Step', 'Angle (°)', 'Color', 'RGB Value'};
col_format = {'numeric', 'char', 'char', 'char'};
col_editable = [false, false, false, false];

uit = uitable(panel_table, ...
    'ColumnName', col_names, ...
    'ColumnFormat', col_format, ...
    'ColumnEditable', col_editable, ...
    'ColumnWidth', {50, 85, 95, 140}, ...
    'RowName', [], ...
    'Position', [15, 65, 395, 320], ...
    'Data', cell(0, 4));

% Remove Selected Row button
btn_remove = uibutton(panel_table, 'push', ...
    'Text', 'Remove Selected Row', ...
    'Enable', 'off', ...
    'Position', [15, 20, 180, 32]);

% Clear Table button
btn_clear = uibutton(panel_table, 'push', ...
    'Text', 'Clear All', ...
    'Position', [230, 20, 180, 32]);

% Track selected table row
selected_row = [];
uit.CellSelectionCallback = @(src, event) table_selection_changed(event, btn_remove);

%% 5. BUTTON CALLBACKS

btn_add.ButtonPushedFcn = @(src, event) add_selection();
btn_remove.ButtonPushedFcn = @(src, event) remove_selection();
btn_reset.ButtonPushedFcn = @(src, event) reset_all();
btn_clear.ButtonPushedFcn = @(src, event) reset_all();

% Return figure handle if requested
if nargout > 0
    varargout{1} = fig;
end

%% 6. HELPER & CALLBACK FUNCTIONS

    function update_color_swatch(src, swatch_handle)
        if isempty(src.Value) || strcmp(src.Value, '(No colors left)')
            swatch_handle.BackgroundColor = [0.94 0.94 0.94];
            return;
        end
        match_idx = find(strcmp(init_color_names, src.Value), 1);
        if ~isempty(match_idx)
            swatch_handle.BackgroundColor = init_color_values{match_idx} / 255;
        else
            swatch_handle.BackgroundColor = [0.94 0.94 0.94];
        end
    end

    function table_selection_changed(event, remove_btn)
        if ~isempty(event.Indices)
            selected_row = event.Indices(1);
            remove_btn.Enable = 'on';
        else
            selected_row = [];
            remove_btn.Enable = 'off';
        end
    end

    function add_selection()
        if isempty(available_angles) || isempty(available_color_names)
            lbl_status.Text = 'No more angles or colors available to select.';
            return;
        end

        % Get selected values
        chosen_angle = sscanf(dd_angle.Value, '%d');
        chosen_color = dd_color.Value;
        
        match_idx = find(strcmp(init_color_names, chosen_color), 1);
        chosen_rgb = init_color_values{match_idx};

        % Append to Table
        current_data = uit.Data;
        step_num = size(current_data, 1) + 1;
        rgb_str = sprintf('[%d, %d, %d]', chosen_rgb(1), chosen_rgb(2), chosen_rgb(3));
        new_row = {step_num, sprintf('%d°', chosen_angle), chosen_color, rgb_str};
        uit.Data = [current_data; new_row];

        % Remove selected angle from available list
        available_angles(available_angles == chosen_angle) = [];

        % Remove selected color from available list
        available_color_names(strcmp(available_color_names, chosen_color)) = [];

        % Refresh dropdown menus
        refresh_dropdowns();

        % Update GameState and base workspace
        sync_gamestate();

        % Update status message
        if isempty(available_angles) || isempty(available_color_names)
            lbl_status.Text = sprintf('Added: %d° with %s. All selections are complete!', chosen_angle, chosen_color);
        else
            lbl_status.Text = sprintf('Added: %d° with %s. Item removed from selection list.', chosen_angle, chosen_color);
        end
    end

    function remove_selection()
        if isempty(selected_row) || isempty(uit.Data) || selected_row > size(uit.Data, 1)
            return;
        end

        % Extract row data
        row_to_remove = uit.Data(selected_row, :);
        angle_str = row_to_remove{2}; % e.g. "45°"
        color_name = row_to_remove{3}; % e.g. "Green"

        % Parse angle back to number
        angle_val = sscanf(angle_str, '%d');

        % Remove from table
        current_data = uit.Data;
        current_data(selected_row, :) = [];

        % Re-index step column
        for i = 1:size(current_data, 1)
            current_data{i, 1} = i;
        end
        uit.Data = current_data;

        % Restore angle back to available list (keep sorted)
        if ~ismember(angle_val, available_angles)
            available_angles = sort([available_angles, angle_val]);
        end

        % Restore color back to available list (in initial canonical order)
        if ~ismember(color_name, available_color_names)
            is_present = ismember(init_color_names, [available_color_names, {color_name}]);
            available_color_names = init_color_names(is_present);
        end

        % Reset selection
        selected_row = [];
        btn_remove.Enable = 'off';

        % Refresh dropdown menus
        refresh_dropdowns();

        % Update GameState and base workspace
        sync_gamestate();

        lbl_status.Text = sprintf('Removed %s at %d°. Returned to selection lists.', color_name, angle_val);
    end

    function reset_all()
        % Reset lists to initial states
        available_angles = init_angle_degrees;
        available_color_names = init_color_names;

        % Clear table
        uit.Data = cell(0, 4);
        selected_row = [];
        btn_remove.Enable = 'off';

        % Refresh dropdown menus
        refresh_dropdowns();

        % Update GameState and base workspace
        sync_gamestate();

        lbl_status.Text = 'All selections have been reset. Initial lists restored.';
    end

    function refresh_dropdowns()
        % Update Angle dropdown
        if ~isempty(available_angles)
            items_angle = arrayfun(@(a) sprintf('%d°', a), available_angles, 'UniformOutput', false);
            dd_angle.Items = items_angle;
            dd_angle.Value = items_angle{1};
            dd_angle.Enable = 'on';
        else
            dd_angle.Items = {'(No angles left)'};
            dd_angle.Value = '(No angles left)';
            dd_angle.Enable = 'off';
        end

        % Update Color dropdown
        if ~isempty(available_color_names)
            dd_color.Items = available_color_names;
            dd_color.Value = available_color_names{1};
            dd_color.Enable = 'on';
            match_idx = find(strcmp(init_color_names, available_color_names{1}), 1);
            swatch.BackgroundColor = init_color_values{match_idx} / 255;
        else
            dd_color.Items = {'(No colors left)'};
            dd_color.Value = '(No colors left)';
            dd_color.Enable = 'off';
            swatch.BackgroundColor = [0.94 0.94 0.94];
        end

        % Enable/disable Add button
        if isempty(available_angles) || isempty(available_color_names)
            btn_add.Enable = 'off';
        else
            btn_add.Enable = 'on';
        end
    end

    function sync_gamestate()
        % Sync remaining available options and current table with GameState
        gameState.available_positions = available_angles;
        
        if ~isempty(available_color_names)
            rgb_matrix = zeros(length(available_color_names), 3);
            for k = 1:length(available_color_names)
                idx = find(strcmp(init_color_names, available_color_names{k}), 1);
                rgb_matrix(k, :) = init_color_values{idx};
            end
            gameState.available_colors = rgb_matrix;
        else
            gameState.available_colors = [];
        end
        
        gameState.desired_configuration = uit.Data;
        assignin('base', 'gameState', gameState);
        assignin('base', 'configTable', uit.Data);
    end

end
