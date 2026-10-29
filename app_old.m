% application for milestone 3
% housekeeping
clear all
close all
clc

%% INIT
% variables
red = [160, 50, 35]; % [255, 0, 0]
green = [100, 150, 140]; % [0, 255, 0]
blue = [30, 50, 110]; % [0, 0, 255]
yellow = [190, 160, 80]; % ideal [255, 255, 0] 
black = [0, 0, 0];
white = [255, 255, 255];

% initialize game state
gameState = GameState();
gameState.detected_objects = [];
gameState.available_colors = [red; green; blue; yellow; black; white];
gameState.desired_configuration = [];
gameState.images.image_background = []; % initialized to check if background image is empty

modelName = 'SpringMotorModel_1_';
set_param([modelName, '/Constant1'], 'Value', num2str(0));

% Create a modern UI figure window
fig = uifigure('Name', 'Viewer', 'Position', [100 100 1200 400]);

%% COMPUTER VISION FUNCTION

function [angle_change] = determine_angle_difference(imgHandle_cv, cam, gameState, ptsHandle, cand_color, available_colors, reference_axis)
    % grab snapshot and change image data
    angle_change = 0;
    try
        % variables
        color_threshold = 350;
        area_min = 4000;
        area_max = 6500;
        ref_point_1 = [reference_axis(1), reference_axis(2)]; % forms reference axis
        ref_point_2 = [reference_axis(3), reference_axis(4)]; % forms reference axis

        % get frame
        frame = snapshot(cam);
        imgHandle_cv.CData = frame;
    
        % process image
        gameState.images.image_current = frame;
        image_background = gameState.images.image_background;
        [objects, images] = image_processing.get_objects_from_image(image_background, frame);
    
        gameState.detected_objects = objects;
        gameState.images = images;
    
        % Extract coordinates and update point positions directly
        if (isempty(objects))
            error("No objects detected");
        end


        len = length(objects);
        allX = [objects(1:len).x];
        allY = [objects(1:len).y];
    
        ptsHandle.XData = allX;
        ptsHandle.YData = allY;
    
        % determine location of color point
        candidates_color = objects([]);
        candidates_final = objects([]);

        for i = 1:1:len
            % objects(i)
            color = objects(i).rgb_mean;
            [min_value, color_quant] = image_processing.quantize_object_color(color, available_colors);
            if (isequal(color_quant, cand_color) && (min_value <= color_threshold))
                candidates_color(end + 1) = objects(i);
            end
        end
    
        % calculate length
        len_cand = length(candidates_color);
    
        for i = 1:1:len_cand
            candidates_color(i)
            area = candidates_color(i).area;
            if ((area >= area_min) && (area <= area_max))
                candidates_final(end + 1) = candidates_color(i);
            end
        end
    
        % check if there is only one candidate
        if (length(candidates_final) ~= 1)
            error("%d number of objects founds", length(candidates_final));
        end
    
        % get object
        fprintf("-- Object --")
        object = candidates_final(1)
        object_point = [object.x, object.y]; % location of point
    
        % calculate angle between point and reference axis
        [angle_change] = image_processing.calculate_angle(object_point, ref_point_1, ref_point_2);

        modelName = 'SpringMotorModel_1_';
        angle_current = str2double(get_param([modelName, '/Constant1'], 'Value'));
        angle_change = -angle_change + angle_current;
        
    catch ME % print error
        warning('Computer Vision Error: %s', ME.message);
    end
end

function move_motor(angle_change)
    if isnan(angle_change), return; end
    modelName = 'SpringMotorModel_1_';

    try % push angle into desiredPosition Block
        set_param([modelName, '/Constant1'], 'Value', num2str(angle_change));
        fprintf('Successfully sent %.2f degrees to the hardware.\n', angle_change);

    catch ME % print error if encountered
        warning('Motor Error: %s', ME.message);
    end
end

%% CAMERA VIEWER

% initialize viewer
ax = uiaxes(fig, 'Position', [250 50 500 300]);
ax.XTick = [];
ax.YTick = [];
ax.Toolbar.Visible = 'off';

% init camera object
cam = webcam('Brio 100'); % (default camera, change later?)
firstFrame = snapshot(cam);
gameState.images.image_background = firstFrame;
[img_height, img_width, ~] = size(firstFrame);
reference_axis = [img_width/2, img_height/2, img_width, img_height/2];

% create image 
imgHandle = image(ax, firstFrame);
axis(ax, 'image'); % maintain aspect ratio

hold(ax, 'on');
plot(ax, [reference_axis(1), reference_axis(3)], [reference_axis(2), reference_axis(4)], 'g--', 'LineWidth', 2);
% plot(ax, [reference_axis(1), reference_axis(2)], 'go', 'MarkerFAceColor', 'green', 'MarkerSize', 6);
hold(ax, 'off');

% timer for polling 
vidTimer = timer(...
    'ExecutionMode', 'fixedSpacing', ...
    'BusyMode','drop', ...
    'StartDelay', 0.5, ...
    'Period', 0.33, ...
    'TimerFcn', @(~, ~) updateFrame(imgHandle, cam));



% cleanup when closing the window
fig.CloseRequestFcn = @(~, ~) cleanup(vidTimer, fig, cam);

function updateFrame(imgHandle, cam)
    % check if image and camera still exist
    if ~isvalid(imgHandle) || ~isvalid(cam)
        return;
    end

    % grab snapshot and change image data
    try
        frame = snapshot(cam);
        imgHandle.CData = frame;
        drawnow limitrate;
    catch ME
        % print error
        warning('Stream error: %s', ME.message);
    end
end

% clean up
function cleanup(vidTimer, fig, cam)
    stop(vidTimer);
    delete(vidTimer);
    delete(fig);
    clear cam;
end

%% DROPDOWN MENUS

% create color dropdown
color_names = {'Red', 'Green', 'Blue', 'Yellow', 'Black'};
color_values = {red, green, blue, yellow, black};
initial_name = color_names{1};
initial_value = color_values{1};

color_dd = uidropdown(fig, ...
    'Position', [900 200 200 30], ...
    'Items', color_names, ...
    'ItemsData', color_values, ...
    'Value', color_values{1}); 

% create label for displaying output
color_lbl = uilabel(fig, ...
    'Position', [900 130 300 30], ...
    'Text', sprintf('Selected Value: %s (%d, %d, %d)', initial_name, initial_value), ...
    'HorizontalAlignment', 'center');

% assign callback selection change
color_dd.ValueChangedFcn = @(src, event) color_dropdown_changed(src, color_lbl);

function color_dropdown_changed(src, lbl)
    selected_value = src.Value;
    
    match_idx = cellfun(@(c) isequal(c, selected_value), src.ItemsData);
    selected_name = src.Items{match_idx};
    
    lbl.Text = sprintf('Selected Value: %s (%d, %d, %d)', selected_name, selected_value);
    fprintf('Saved value selected: (%d, %d, %d)\n', selected_value);
end

%% COMPUTER VISION

% initialize bg viewer
ax_bg = uiaxes(fig, 'Position', [25 0 200 200]);
ax_bg.XTick = [];
ax_bg.YTick = [];
ax_bg.Toolbar.Visible = 'off';

% create bg image 
imgHandle_bg = image(ax_bg, firstFrame); % default to first frame
axis(ax_bg, 'image'); % maintain aspect ratio

% background capture
btn_bg = uibutton(fig, 'push', ...
    'Text', 'Capture Background', ...
    'Position', [900 350 200 30], ...
    'ButtonPushedFcn', @(src, event) captureBackground(imgHandle_bg, cam, gameState));

function captureBackground(imgHandle_bg, cam, gameState)
    % check if image and camera still exist
    if ~isvalid(imgHandle_bg) || ~isvalid(cam)
        return;
    end
    
    % grab snapshot and change image data
    try
        frame = snapshot(cam);
        imgHandle_bg.CData = frame;
        gameState.images.image_background = frame; % update background
    catch ME % print error
        warning('Stream error: %s', ME.message);
    end
end

% initialize cv viewer
ax_cv = uiaxes(fig, 'Position', [25 225 200 200]);
ax_cv.XTick = [];
ax_cv.YTick = [];
ax_cv.Toolbar.Visible = 'off';

imgHandle_cv = image(zeros(img_height, img_width, 3, 'uint8'), 'Parent', ax_cv);
hold(ax_cv, 'on');

% Create an empty line handle for the points
ptsHandle = plot(ax_cv, NaN, NaN, 'ko', 'MarkerFaceColor', 'red');
hold(ax_cv, 'off');

% init cv camera object

% create cv image 
axis(ax_cv, 'image'); % maintain aspect ratio

% background capture
btn_cv = uibutton(fig, 'push', ...
    'Text', 'Move', ...
    'Position', [900 60 200 30], ...
    'ButtonPushedFcn', @(src, event) cvPipeline(imgHandle_cv, cam, gameState, ptsHandle, color_dd, reference_axis));

function cvPipeline(imgHandle_cv, cam, gameState, ptsHandle, color_dd, reference_axis)
    cand_color = color_dd.Value;
    angle_margin = 15;
    available_colors = gameState.available_colors;
    angle_change = determine_angle_difference(imgHandle_cv, cam, gameState, ptsHandle, cand_color, available_colors, reference_axis);
    
    
    % variables for while loop
    i = 0;
    angle_dif = 100000; % arbitary large number
    modelName = 'SpringMotorModel_1_';
    

    % continue updating until correct
    while (abs(angle_dif) > angle_margin && i < 4)
        % get current angle
        angle_current = str2double(get_param([modelName, '/Constant1'], 'Value'))
        
        % move motor
        move_motor(angle_change);

        % update ui then wait
        drawnow;
        pause(1.5);

        % get new angle and calculate difference
        new_angle = determine_angle_difference(imgHandle_cv, cam, gameState, ptsHandle, cand_color, available_colors, reference_axis)
        angle_dif = -new_angle + angle_current
        drawnow;
        i = i + 1;
    end

    fprintf("Looped %d times\n", i);
end


% start video timer
start(vidTimer);