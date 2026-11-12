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
    data.canonical_colors.red = [11 22 33];
    data.washer_qualification.area_min = 1234;
    writeJson(path, data);
    cleanupFile = onCleanup(@() deleteIfExists(path)); %#ok<NASGU>
    [fig, state] = cv_tuner('synthetic', path);
    cleanupFigure = onCleanup(@() closeIfValid(fig)); %#ok<NASGU>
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
    verifyEqual(testCase, saved.washer_qualification.area_max, 4321);
    verifyEqual(testCase, saved.washer_qualification.color_threshold, 77);
    verifyEqual(testCase, saved.cv_pipeline.iou_threshold, 0.4);
end

function testCreatesNewConfigAndReusesPath(testCase)
    fig = cv_tuner('synthetic');
    cleanupFigure = onCleanup(@() closeIfValid(fig)); %#ok<NASGU>
    openButton = findall(fig, 'Tag', 'openColors');
    openButton.ButtonPushedFcn(openButton, []);
    popup = findall(groot, 'Tag', 'cvTunerColors');
    button = findall(popup, 'Tag', 'saveConfig');
    button.ButtonPushedFcn(button, []);
    status = findall(popup, 'Tag', 'configStatus').Text;
    verifyTrue(testCase, startsWith(status, 'Saved: '));
    path = extractAfter(status, 'Saved: ');
    cleanupFile = onCleanup(@() deleteIfExists(path)); %#ok<NASGU>
    verifyEqual(testCase, string(fileparts(path)), string(fullfile(pwd, 'configs', 'app')));
    saved = jsondecode(fileread(path));
    verifyTrue(testCase, isfield(saved, 'board_geometry'));
    field = findall(fig, 'Tag', 'areaMin');
    field.Value = 2222;
    button.ButtonPushedFcn(button, []);
    verifyEqual(testCase, findall(popup, 'Tag', 'configStatus').Text, status);
    saved = jsondecode(fileread(path));
    verifyEqual(testCase, saved.washer_qualification.area_min, 2222);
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
