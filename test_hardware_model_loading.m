function test_hardware_model_loading()
% Reject unsafe saved callbacks before any load; never compile or connect.
    root = fileparts(mfilename('fullpath'));
    model = 'SpringMotorModel_1_';
    modelPath = fullfile(root, [model '.slx']);
    folder = tempname;
    mkdir(folder);
    folderCleanup = onCleanup(@() rmdir(folder, 's'));
    unzip(modelPath, folder);
    doc = xmlread(fullfile(folder, 'simulink', 'blockdiagram.xml'));
    params = doc.getElementsByTagName('P');
    for k = 0:params.getLength()-1
        p = params.item(k);
        if strcmp(char(p.getAttribute('Name')), 'PreLoadFcn')
            assert(isempty(strtrim(char(p.getTextContent()))), ...
                'test_hardware_model_loading:UnsafePreload', ...
                'Saved PreLoadFcn must be empty before the model may be loaded.');
        end
    end
    assert(~bdIsLoaded(model), 'Close the model before cold-load verification.');
    modelFile = java.io.File(modelPath);
    before = java.nio.file.Files.readAllBytes(modelFile.toPath());
    figures = findall(groot, 'Type', 'figure');
    previous = BoardController.active_instance();
    controllerCleanup = onCleanup(@() BoardController.active_instance(previous));
    sentinel = struct('cold_load_sentinel', true);
    BoardController.active_instance(sentinel);
    % Fail immediately if loading attempts to launch either app or camera.
    guard = fullfile(folder, 'guards'); mkdir(guard);
    for name = {'app', 'webcam'}
        f = fopen(fullfile(guard, [name{1} '.m']), 'w');
        fprintf(f, 'function varargout = %s(varargin)\nerror(''test_hardware_model_loading:SideEffect'',''Model load attempted %s.'');\nend\n', name{1}, name{1});
        fclose(f);
    end
    oldPath = path;
    pathCleanup = onCleanup(@() path(oldPath));
    addpath(root, '-begin');
    addpath(guard, '-begin');
    oldFolder = pwd;
    cwdCleanup = onCleanup(@() cd(oldFolder));
    cd(guard);
    assert(strcmp(which('app'), fullfile(guard, 'app.m')));
    assert(strcmp(which('webcam'), fullfile(guard, 'webcam.m')));
    modelCleanup = onCleanup(@() closeLoadedModel(model));
    load_system(modelPath);
    assert(isempty(get_param(model, 'PreLoadFcn')));
    assert(strcmp(get_param(model, 'SimulationStatus'), 'stopped'));
    assert(strcmp(get_param(model, 'ExtModeConnected'), 'off'));
    assert(isequal(BoardController.active_instance(), sentinel), ...
        'Cold loading replaced the existing active controller.');
    assert(isempty(setdiff(findall(groot, 'Type', 'figure'), figures)), ...
        'Cold loading opened an operator figure.');
    clear modelCleanup;
    assert(isequal(java.nio.file.Files.readAllBytes(modelFile.toPath()), before), 'Cold loading changed the saved model.');
    clear cwdCleanup pathCleanup controllerCleanup;
    fprintf('PASS: hardware-free cold load, stopped/disconnected, no app/camera/controller side effects.\n');
end


function closeLoadedModel(model)
    if bdIsLoaded(model), close_system(model, 0); end
end
