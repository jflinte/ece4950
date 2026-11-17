function update_hardware_model()
% Reproduce issue #9 model edits using Simulink APIs; never deploys hardware.
% Loading the repaired saved model does not launch app or initialize hardware.
    model = 'SpringMotorModel_1_';
    root = fileparts(fileparts(mfilename('fullpath')));
    assert(~bdIsLoaded(model), 'Close the model before running this standalone script.');
    load_system(fullfile(root, [model '.slx']));
    cleanup = onCleanup(@() close_system(model, 0));
    assert(strcmp(get_param(model, 'SimulationStatus'), 'stopped'), ...
        'Stop the model before changing its saved wiring.');
    assert(strcmp(get_param(model, 'ExtModeConnected'), 'off'), ...
        'Disconnect external mode before changing the saved model.');
    set_param([model '/Constant2'], 'Value', '10');
    if getSimulinkBlockHandle([model '/MagnetCommand']) == -1
        add_block('simulink/Sources/Constant', [model '/MagnetCommand'], ...
            'Value', '0', 'Position', [-385 745 -355 775]);
    end
    if getSimulinkBlockHandle([model '/Magnet Digital Output']) == -1
        add_block('arduinolib/Digital Output', [model '/Magnet Digital Output'], ...
            'pinNumber', '11', 'Position', [-275 731 -155 789]);
        add_line(model, 'MagnetCommand/1', 'Magnet Digital Output/1', ...
            'autorouting', 'on');
    end
    assert(strcmp(get_param(model, 'DefaultParameterBehavior'), 'Tunable'), ...
        'The model must retain tunable parameters for live command constants.');
    save_system(model);
    fprintf('Saved arm startup 10 and MagnetCommand -> digital pin 11.\n');
end
