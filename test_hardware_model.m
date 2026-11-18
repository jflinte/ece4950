function test_hardware_model()
% Verify saved actuator wiring without opening the model or running callbacks.
% For load/update/normal-mode checks see scripts/verify_hardware_model.m.
    root = fileparts(mfilename('fullpath'));
    folder = tempname;
    mkdir(folder);
    cleanup = onCleanup(@() rmdir(folder, 's'));
    unzip(fullfile(root, 'SpringMotorModel_1_.slx'), folder);
    doc = xmlread(fullfile(folder, 'simulink', 'systems', 'system_root.xml'));
    blocks = doc.getElementsByTagName('Block');
    byName = containers.Map;
    for k = 0:blocks.getLength()-1
        block = blocks.item(k);
        byName(char(block.getAttribute('Name'))) = block;
    end
    % The zero selector routes Constant1 (third input) into the motor error
    % calculation. Dashboard/manual mode selects desiredPosition instead.
    setpointSwitch = byName('Switch');
    selector = byName('Constant');
    motorSetpoint = byName('Constant1');
    assert(strcmp(char(motorSetpoint.getAttribute('BlockType')), 'Constant'));
    assert(strcmp(parameter(motorSetpoint, 'Value'), '0'), 'Board must default to zero degrees.');
    assert(strcmp(char(setpointSwitch.getAttribute('BlockType')), 'Switch'));
    assert(strcmp(parameter(setpointSwitch, 'Criteria'), 'u2 > Threshold'));
    threshold = parameter(setpointSwitch, 'Threshold');
    % SLX omits the Simulink Switch default Threshold=0.
    % https://www.mathworks.com/help/simulink/slref/switch.html
    if isempty(threshold), threshold = '0'; end
    threshold = str2double(threshold);
    selectorValue = str2double(parameter(selector, 'Value'));
    assert(selectorValue == 0 && threshold == 0, ...
        'Saved selector must choose the absolute Constant1 motor target.');
    assert(selectorValue <= threshold && 1 > threshold, ...
        'Selector zero must pass input 3; selector one must pass manual input 1.');
    assertConnected(doc, byName('Constant1'), setpointSwitch, 3);
    assertConnected(doc, selector, setpointSwitch, 2);
    assertConnected(doc, byName('desiredPosition'), setpointSwitch, 1);
    assertConnected(doc, setpointSwitch, byName('Sum1'));
    assert(strcmp(parameter(byName('Sum1'), 'Inputs'), '|+-'));
    assertConnected(doc, byName('Motor'), byName('Sum1'), 2);
    assertConnected(doc, byName('Sum1'), byName('PID Controller'));
    assertConnected(doc, byName('PID Controller'), byName('Motor'));
    assert(isKey(byName, 'MagnetCommand'), ...
        'Model must contain a root MagnetCommand constant.');
    magnet = byName('MagnetCommand');
    assert(strcmp(char(magnet.getAttribute('BlockType')), 'Constant'));
    assert(strcmp(parameter(magnet, 'Value'), '0'), 'Magnet must default off.');
    assert(strcmp(parameter(byName('Constant2'), 'Value'), '10'), ...
        'Arm must start at 10 degrees.');
    assert(strcmp(parameter(byName('Standard Servo Write'), 'pinNumber'), '9'));
    assert(strcmp(parameter(byName('Standard Servo Write'), 'SourceBlock'), ...
        'arduinolib/Standard Servo Write'));
    assertConnected(doc, byName('Constant2'), byName('Standard Servo Write'));
    magnetOutput = byName('Magnet Digital Output');
    assert(strcmp(parameter(magnetOutput, 'SourceBlock'), 'arduinolib/Digital Output'));
    assert(strcmp(parameter(magnetOutput, 'pinNumber'), '11'));
    assertConnected(doc, magnet, magnetOutput);
    motor = xmlread(fullfile(folder, 'simulink', 'systems', 'system_147.xml'));
    motorText = fileread(fullfile(folder, 'simulink', 'systems', 'system_147.xml'));
    assert(contains(motorText, '<P Name="pinNumber">30</P>'));
    assert(contains(motorText, '<P Name="pinNumber">31</P>'));
    assert(contains(motorText, '<P Name="pinNumber">5</P>'));
    assert(contains(motorText, '<P Name="PinA">2</P>'));
    assert(contains(motorText, '<P Name="PinB">3</P>'));
    assert(contains(motorText, '<P Name="Encoder">0</P>'));
    assert(contains(motorText, '<P Name="SampleTime">0.001</P>'));
    assert(~isempty(motor));
    fprintf('PASS: saved motor setpoint selection, startup values, actuator wiring and pins.\n');
end

function value = parameter(block, name)
    value = '';
    params = block.getElementsByTagName('P');
    for k = 0:params.getLength()-1
        p = params.item(k);
        if strcmp(char(p.getAttribute('Name')), name)
            value = char(p.getTextContent());
            return;
        end
    end
end

function assertConnected(doc, source, destination, destinationInput)
    if nargin < 4, destinationInput = 1; end
    sourcePort = [char(source.getAttribute('SID')) '#out:1'];
    destinationPort = sprintf('%s#in:%d',char(destination.getAttribute('SID')),destinationInput);
    lines = doc.getElementsByTagName('Line');
    for k = 0:lines.getLength()-1
        line = lines.item(k);
        if strcmp(parameter(line, 'Src'), sourcePort)
            % A source can fan out through arbitrarily nested Branch nodes.
            destinations = line.getElementsByTagName('P');
            for j = 0:destinations.getLength()-1
                p = destinations.item(j);
                if strcmp(char(p.getAttribute('Name')), 'Dst') && ...
                        strcmp(char(p.getTextContent()), destinationPort)
                    return;
                end
            end
        end
    end
    error('test_hardware_model:MissingWire', 'Missing wire %s -> %s.', sourcePort, destinationPort);
end
