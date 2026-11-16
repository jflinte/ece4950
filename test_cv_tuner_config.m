function tests = test_cv_tuner_config
    tests = functiontests(localfunctions);
end

function testPopupLifecycle(testCase)
    fig = cv_tuner('synthetic');
    cleanupFigure = onCleanup(@() closeIfValid(fig)); %#ok<NASGU>
    button = findall(fig, 'Tag', 'openColors');
    verifyNotEmpty(testCase, button);
    button.ButtonPushedFcn(button, []);
    popup = findall(groot, 'Tag', 'cvTunerColors');
    verifyNumElements(testCase, popup, 1);
    colors = findall(popup, 'Tag', 'canonicalColors');
    colors.Data{1, 2} = 42;
    colors.CellEditCallback(colors, []);
    close(popup);
    button.ButtonPushedFcn(button, []);
    popup = findall(groot, 'Tag', 'cvTunerColors');
    colors = findall(popup, 'Tag', 'canonicalColors');
    verifyEqual(testCase, colors.Data{1, 2}, 42);
    close(fig);
    verifyFalse(testCase, isvalid(popup));
end

function testLoadsEditsAndSavesConfig(testCase)
    path = [tempname, '.json'];
    data = jsondecode(fileread(fullfile('configs', 'app', 'config_simulation.json')));
    data.extra_marker = 'preserve-me';
    data.app_ui = struct('enable_background_capture',false,'enable_reference_drag',false);
    data.app_ui.deployment_marker = 'keep-nested-field';
    data.board_geometry.reference_axis_deg = 300;
    data.canonical_colors.red = [11 22 33];
    data.washer_qualification.area_min = 1234;
    writeJson(path, data);
    cleanupFile = onCleanup(@() deleteIfExists(path)); %#ok<NASGU>
    [fig, state] = cv_tuner('synthetic', path);
    cleanupFigure = onCleanup(@() closeIfValid(fig)); %#ok<NASGU>
    axisLine = findall(fig, 'Tag', 'boardReference');
    verifyNumElements(testCase, axisLine, 1);
    delta = [diff(axisLine.XData), diff(axisLine.YData)];
    verifyEqual(testCase, mod(atan2d(-delta(2), delta(1)), 360), 300, 'AbsTol', 1e-10);
    openButton = findall(fig, 'Tag', 'openColors');
    openButton.ButtonPushedFcn(openButton, []);
    popup = findall(groot, 'Tag', 'cvTunerColors');
    colors = findall(popup, 'Tag', 'canonicalColors');
    verifyEqual(testCase, colors.Data{1, 2}, 11);
    verifyEqual(testCase, findall(fig, 'Tag', 'areaMin').Value, 1234);
    colors.Data{1, 2} = 42;
    callback = colors.CellEditCallback;
    callback(colors, []);
    verifyEqual(testCase, state.available_colors(1, :), [42 22 33]);
    readButton = findall(fig, 'Text', 'Read Image (Run CV Pipeline)');
    readButton.ButtonPushedFcn(readButton, []);
    verifyNotEmpty(testCase, state.detected_objects);
    for k = 1:numel(state.detected_objects)
        obj = state.detected_objects(k);
        [~, expected] = image_processing.quantize_object_color(obj.rgb_mean, state.available_colors);
        verifyEqual(testCase, obj.color_quant, expected);
        center = [size(state.images.image_background, 2), size(state.images.image_background, 1)] / 2;
        point = [obj.x, obj.y] - center;
        expectedAngle = mod(atan2d(point(2), point(1)) + 300, 360);
        verifyEqual(testCase, obj.angle, expectedAngle, 'AbsTol', 1e-10);
    end
    reference = findall(fig,'Tag','referenceAngle');
    reference.Value = 450;
    reference.ValueChangedFcn(reference,[]);
    verifyEqual(testCase,reference.Value,90);
    verifyEmpty(testCase,axisLine.ButtonDownFcn);
    verifyEqual(testCase,char(axisLine.PickableParts),'none');
    for k = 1:numel(state.detected_objects)
        obj = state.detected_objects(k);
        point = [obj.x,obj.y]-center;
        verifyEqual(testCase,obj.angle,mod(atan2d(point(2),point(1))+90,360),'AbsTol',1e-10);
    end
    colors.Data{1, 2} = 300;
    callback(colors, []);
    verifyEqual(testCase, colors.Data{1, 2}, 42);
    field = findall(fig, 'Tag', 'areaMax');
    field.Value = 4321;
    field = findall(fig, 'Tag', 'colorThreshold');
    field.Value = 77;
    field = findall(fig, 'Tag', 'iouThreshold');
    field.Value = 0.4;
    saveButton = findall(popup, 'Tag', 'saveConfig');
    saveButton.ButtonPushedFcn(saveButton, []);
    saved = jsondecode(fileread(path));
    verifyEqual(testCase, saved.canonical_colors.red(:)', [42 22 33]);
    verifyEqual(testCase, saved.extra_marker, 'preserve-me');
    verifyEqual(testCase,saved.app_ui,data.app_ui);
    verifyEqual(testCase,saved.board_geometry.reference_axis_deg,90);
    verifyEqual(testCase, saved.washer_qualification.area_max, 4321);
    verifyEqual(testCase, saved.washer_qualification.color_threshold, 77);
    verifyEqual(testCase, saved.cv_pipeline.iou_threshold, 0.4);
end

function testDefaultConfigAndAxis(testCase)
    fig = cv_tuner('synthetic');
    cleanupFigure = onCleanup(@() closeIfValid(fig)); %#ok<NASGU>
    cfg = ConfigManager(ConfigManager.default_config_path());
    verifyEqual(testCase, findall(fig, 'Tag', 'areaMin').Value, cfg.washer_qualification.area_min);
    lines = findall(fig, 'Tag', 'boardReference');
    verifyNotEmpty(testCase, lines);
    delta = [lines(1).XData(2)-lines(1).XData(1), lines(1).YData(2)-lines(1).YData(1)];
    verifyEqual(testCase, mod(atan2d(-delta(2), delta(1)), 360), cfg.board_geometry.reference_axis_deg, 'AbsTol', 1e-10);
    legacy = ConfigManager(struct());
    verifyEqual(testCase, legacy.board_geometry.reference_axis_deg, 120);
end

function writeJson(path, data)
    fid = fopen(path, 'w');
    cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
    fwrite(fid, jsonencode(data), 'char');
end

function closeIfValid(fig)
    if isvalid(fig), close(fig); end
end

function deleteIfExists(path)
    if isfile(path), delete(path); end
end
