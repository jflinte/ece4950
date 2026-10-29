% Set desiredPosition Constant block to variable 'targetAngle'

% Housekeeping
clear;
clc;

modelName = 'SpringMotorModel_1_';
disp('Live motor control active. Type -1 to exit.');

% Path to Constant Block
modelPath = 'SpringMotorModel/Constant1'; 

while true
    % Ask user for the target angle
    userInputValue = input('Enter new angle in degrees (-1 to quit): ');
    
    if userInputValue == -1
        disp('Exiting control loop.');
        break;
    end
    
    % Update the base workspace variable
    targetAngle = userInputValue; 
    
    try
        % Push userInputValue into desiredPosition Block
        set_param([modelName, '/Constant1'], 'Value', num2str(targetAngle));
        
        fprintf('Successfully sent %.2f degrees to the hardware.\n', targetAngle);
    catch ME
        % If error encountered
        fprintf('Error: %s\n', ME.message);
        disp('Make sure Monitor & Tune is actively running in Simulink.');
        break;
    end
end