function update_hardware_model()
% Normalize saved actuator startup values and the magnet pin using Simulink APIs.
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
    set_param([model '/Constant1'], 'Value', '0');
    set_param([model '/Constant2'], 'Value', '10');
    if getSimulinkBlockHandle([model '/MagnetCommand']) == -1
        add_block('simulink/Sources/Constant', [model '/MagnetCommand'], ...
            'Value', '0', 'Position', [-385 745 -355 775]);
    end
    set_param([model '/MagnetCommand'], 'Value', '0');
    if getSimulinkBlockHandle([model '/Magnet Digital Output']) == -1
        add_block('arduinolib/Digital Output', [model '/Magnet Digital Output'], ...
            'pinNumber', '11', 'Position', [-275 731 -155 789]);
        add_line(model, 'MagnetCommand/1', 'Magnet Digital Output/1', ...
            'autorouting', 'on');
    end
    set_param([model '/Magnet Digital Output'], 'pinNumber', '11');
    assert(strcmp(get_param(model, 'DefaultParameterBehavior'), 'Tunable'), ...
        'The model must retain tunable parameters for live command constants.');
    save_system(model);
    fprintf('Saved startup: board 0 degrees, arm 10 degrees, magnet off (digital pin %s).\n', ...
        get_param([model '/Magnet Digital Output'], 'pinNumber'));
end
