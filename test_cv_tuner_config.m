function tests = test_cv_tuner_config
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    % Save probes use copied source: cv_tuner saves beside mfilename.
    sourceRoot = fileparts(mfilename('fullpath'));
    fixture = tempname;
    mkdir(fixture);
    testCase.TestData.originalDirectory = pwd;
    testCase.TestData.originalPath = path;
    testCase.TestData.fixture = fixture;
    files = dir(fullfile(sourceRoot, '*.m'));
    for k = 1:numel(files)
        copyfile(fullfile(sourceRoot, files(k).name), fixture);
    end
    copyfile(fullfile(sourceRoot, 'configs'), fullfile(fixture, 'configs'));
    cd(fixture);
    addpath(fixture, '-begin');
    clear cv_tuner ConfigManager;
    assertFixtureRuntime(testCase);
    defaultPath = ConfigManager.default_config_path();
    data = jsondecode(fileread(defaultPath));
    data.extra_marker = 'implicit-preserve-me';
    data.app_ui.deployment_marker = 'implicit-nested-field';
    writeJson(defaultPath, data);
end

function teardownOnce(testCase)
    close(findall(groot, 'Name', 'Computer Vision Tuner'));
    cd(testCase.TestData.originalDirectory);
    path(testCase.TestData.originalPath);
    clear cv_tuner ConfigManager;
    rmdir(testCase.TestData.fixture, 's');
end

function testImplicitSavePreservesDefaults(testCase)
    exerciseImplicitSave(testCase, false);
end

function testEmptyConfigArgumentIsImplicit(testCase)
    exerciseImplicitSave(testCase, true);
end

function exerciseImplicitSave(testCase, emptyArgument)
    assertFixtureRuntime(testCase);
    defaultPath = ConfigManager.default_config_path();
    originalBytes = readBytes(defaultPath);
    originalData = jsondecode(fileread(defaultPath));
    appDirectory = fullfile(testCase.TestData.fixture, 'configs', 'app');
    before = {dir(fullfile(appDirectory, '*.json')).name};
    if emptyArgument
        fig = cv_tuner('synthetic', []);
    else
        fig = cv_tuner('synthetic');
    end
    cleanupFigure = onCleanup(@() closeIfValid(fig));
    openButton = findall(fig, 'Tag', 'openColors');
    openButton.ButtonPushedFcn(openButton, []);
    popup = findall(groot, 'Tag', 'cvTunerColors');
    colors = findall(popup, 'Tag', 'canonicalColors');
    colors.Data{1, 2} = 43;
    colors.CellEditCallback(colors, []);
    field = findall(fig, 'Tag', 'colorThreshold');
    field.Value = 78;
    reference = findall(fig, 'Tag', 'referenceAngle');
    reference.Value = 75;
    reference.ValueChangedFcn(reference, []);
    saveButton = findall(popup, 'Tag', 'saveConfig');
    assertFixtureRuntime(testCase);
    saveButton.ButtonPushedFcn(saveButton, []);
    verifyEqual(testCase, readBytes(defaultPath), originalBytes, ...
        'Implicit first Save must preserve the default file bytes.');
    after = {dir(fullfile(appDirectory, '*.json')).name};
    created = setdiff(after, before);
    assertNumElements(testCase, created, 1, ...
        'Implicit first Save must create exactly one new JSON.');
    savedPath = fullfile(appDirectory, created{1});
    saved = jsondecode(fileread(savedPath));
    verifyEqual(testCase, saved.canonical_colors.red(1), 43);
    verifyEqual(testCase, saved.washer_qualification.color_threshold, 78);
    verifyEqual(testCase, saved.board_geometry.reference_axis_deg, 75);
    verifyEqual(testCase, saved.extra_marker, originalData.extra_marker);
    verifyEqual(testCase, saved.app_ui, originalData.app_ui);
    field.Value = 79;
    assertFixtureRuntime(testCase);
    saveButton.ButtonPushedFcn(saveButton, []);
    repeated = {dir(fullfile(appDirectory, '*.json')).name};
    verifyEqual(testCase, sort(repeated), sort(after));
    saved = jsondecode(fileread(savedPath));
    verifyEqual(testCase, saved.washer_qualification.color_threshold, 79);
    close(fig);
    fig2 = cv_tuner('synthetic');
    cleanupSecond = onCleanup(@() closeIfValid(fig2));
    openButton = findall(fig2, 'Tag', 'openColors');
    openButton.ButtonPushedFcn(openButton, []);
    popup = findall(groot, 'Tag', 'cvTunerColors');
    saveButton = findall(popup, 'Tag', 'saveConfig');
    assertFixtureRuntime(testCase);
    saveButton.ButtonPushedFcn(saveButton, []);
    nextSession = {dir(fullfile(appDirectory, '*.json')).name};
    assertNumElements(testCase, setdiff(nextSession, after), 1);
    verifyTrue(testCase, isfile(savedPath));
    verifyEqual(testCase, readBytes(defaultPath), originalBytes);
end

function assertFixtureRuntime(testCase)
    fixture = testCase.TestData.fixture;
    assertEqual(testCase, which('cv_tuner'), fullfile(fixture, 'cv_tuner.m'));
    assertEqual(testCase, which('ConfigManager'), fullfile(fixture, 'ConfigManager.m'));
    [ok, attributes] = fileattrib(ConfigManager.default_config_path());
    assertTrue(testCase, ok);
    assertEqual(testCase, attributes.Name, ...
        fullfile(fixture, 'configs', 'app', 'config_simulation.json'));
end

function bytes = readBytes(filename)
    fid = fopen(filename, 'rb');
    cleanup = onCleanup(@() fclose(fid));
    bytes = fread(fid, Inf, '*uint8');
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
    assertFixtureRuntime(testCase);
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
