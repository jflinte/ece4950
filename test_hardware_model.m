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
    fprintf('PASS: saved model startup values, magnet wiring, servo and motor pins.\n');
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

function assertConnected(doc, source, destination)
    sourcePort = [char(source.getAttribute('SID')) '#out:1'];
    destinationPort = [char(destination.getAttribute('SID')) '#in:1'];
    lines = doc.getElementsByTagName('Line');
    for k = 0:lines.getLength()-1
        line = lines.item(k);
        if strcmp(parameter(line, 'Src'), sourcePort) && ...
                strcmp(parameter(line, 'Dst'), destinationPort)
            return;
        end
    end
    error('test_hardware_model:MissingWire', 'Missing wire %s -> %s.', sourcePort, destinationPort);
end
