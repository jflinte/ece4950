function test_update_hardware_model()
% Exercise only a copied model and helper while stopped and disconnected.
    root = fileparts(mfilename('fullpath'));
    model = 'SpringMotorModel_1_';
    assert(~bdIsLoaded(model), 'Close the model before running this test.');
    folder = tempname;
    scripts = fullfile(folder, 'scripts');
    mkdir(scripts);
    modelFile = [model '.slx'];
    modelPath = fullfile(folder, modelFile);
    helperPath = fullfile(scripts, 'update_hardware_model.m');
    oldFolder = pwd;
    cleanup = onCleanup(@() cleanupFixture(model, modelPath, oldFolder, folder));
    copyfile(fullfile(root, modelFile), modelPath);
    copyfile(fullfile(root, 'scripts', 'update_hardware_model.m'), helperPath);
    checkPin = @test_hardware_model_magnet_pin;
    cd(scripts);
    assert(strcmp(which('update_hardware_model'), helperPath), ...
        'The helper must resolve to the temporary copy.');
    runHelper = @update_hardware_model;
    helperInfo = functions(runHelper);
    assert(strcmp(helperInfo.file, helperPath), ...
        'The function handle must target the copied helper.');

    loadFixture(model, modelPath);
    set_param([model '/Magnet Digital Output'], 'pinNumber', '51');
    save_system(model);
    close_system(model, 0);
    runHelper();
    checkPin(modelPath);
    firstSave = savedBehavior(modelPath);
    runHelper();
    checkPin(modelPath);
    secondSave = savedBehavior(modelPath);
    assert(isequal(firstSave(:, 1), secondSave(:, 1)), ...
        'Repeated normalization changed the model XML member list.');
    for k = 1:size(firstSave, 1)
        assert(strcmp(firstSave{k, 2}, secondSave{k, 2}), ...
            'Repeated normalization changed %s.', firstSave{k, 1});
    end

    % A missing output must still be created on pin 11 and wired to the command.
    loadFixture(model, modelPath);
    delete_line(model, 'MagnetCommand/1', 'Magnet Digital Output/1');
    delete_block([model '/Magnet Digital Output']);
    save_system(model);
    close_system(model, 0);
    runHelper();
    checkPin(modelPath);
    fprintf('PASS: isolated updater corrects, preserves, and creates the pin 11 output.\n');
end

function snapshot = savedBehavior(modelPath)
    folder = tempname;
    mkdir(folder);
    cleanup = onCleanup(@() rmdir(folder, 's'));
    unzip(modelPath, folder);
    simulink = fullfile(folder, 'simulink');
    files = [dir(fullfile(simulink, 'systems', 'system*.xml')); ...
        dir(fullfile(simulink, 'blockdiagram.xml')); ...
        dir(fullfile(simulink, 'configSet*.xml'))];
    snapshot = cell(numel(files), 2);
    for k = 1:numel(files)
        name = files(k).name;
        content = fileread(fullfile(files(k).folder, name));
        if strcmp(name, 'blockdiagram.xml')
            % Simulink increments the model version on every save.
            content = regexprep(content, '%&lt;AutoIncrement:[0-9]+&gt;', '%&lt;AutoIncrement&gt;');
        end
        snapshot(k, :) = {name, content};
    end
end

function loadFixture(model, modelPath)
    load_system(modelPath);
    assert(strcmp(get_param(model, 'FileName'), modelPath), ...
        'Only the temporary model may be modified.');
    assert(strcmp(get_param(model, 'SimulationStatus'), 'stopped') && ...
        strcmp(get_param(model, 'ExtModeConnected'), 'off'), ...
        'The fixture must be stopped and disconnected.');
end

function cleanupFixture(model, modelPath, oldFolder, folder)
    if bdIsLoaded(model) && strcmp(get_param(model, 'FileName'), modelPath)
        close_system(model, 0);
    end
    cd(oldFolder);
    rmdir(folder, 's');
end
