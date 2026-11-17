function report = verify_hardware_model()
% Attempt host-only load/update/compile/simulation; never build or deploy.
% Loading the repaired saved model does not launch app or initialize hardware.
% All simulation mode changes below are in memory and discarded on close.
    root = fileparts(fileparts(mfilename('fullpath')));
    model = 'SpringMotorModel_1_';
    test_hardware_model();
    assert(~bdIsLoaded(model), 'Close the model before running this standalone script.');
    load_system(fullfile(root, [model '.slx']));
    cleanup = onCleanup(@() close_system(model, 0));
    assert(strcmp(get_param(model, 'SimulationStatus'), 'stopped'));
    assert(strcmp(get_param(model, 'ExtModeConnected'), 'off'));
    report = struct('load', true, 'update', false, 'compile', false, 'simulation', false);
    fprintf('Loaded: mode=%s, status=%s, ExtModeConnected=%s, parameters=%s\n', ...
        get_param(model, 'SimulationMode'), get_param(model, 'SimulationStatus'), ...
        get_param(model, 'ExtModeConnected'), get_param(model, 'DefaultParameterBehavior'));
    assert(strcmp(get_param(model, 'DefaultParameterBehavior'), 'Tunable'));
    set_param(model, 'SimulationMode', 'normal');
    try
        set_param(model, 'SimulationCommand', 'update');
        report.update = true;
        fprintf('PASS: diagram update.\n');
    catch err
        fprintf('BLOCKED diagram update [%s]: %s\n', err.identifier, err.message);
    end
    try
        SpringMotorModel_1_([], [], [], 'compile');
        report.compile = true;
        SpringMotorModel_1_([], [], [], 'term');
        fprintf('PASS: host compile.\n');
    catch err
        fprintf('BLOCKED host compile [%s]: %s\n', err.identifier, err.message);
    end
    % The custom encoder is target code. Never replace it with a fake sensor
    % or run an external-mode simulation merely to obtain a passing result.
    if report.update && report.compile
        try
            sim(model, 'SimulationMode', 'normal', 'StopTime', '0.01');
            report.simulation = true;
            fprintf('PASS: normal-mode simulation.\n');
        catch err
            fprintf('BLOCKED normal-mode simulation [%s]: %s\n', err.identifier, err.message);
        end
    else
        fprintf('SKIPPED normal-mode simulation: diagram update/compile prerequisites failed.\n');
    end
    disp(report);
end
