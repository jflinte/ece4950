function test_hardware_model_magnet_pin(modelPath)
% Check saved electromagnet wiring without loading Simulink or running model callbacks.
    if nargin < 1
        root = fileparts(mfilename('fullpath'));
        modelPath = fullfile(root, 'SpringMotorModel_1_.slx');
    end
    folder = tempname;
    mkdir(folder);
    cleanup = onCleanup(@() rmdir(folder, 's'));
    unzip(modelPath, folder);
    doc = xmlread(fullfile(folder, 'simulink', 'systems', 'system_root.xml'));
    system = doc.getDocumentElement();
    output = rootBlock(system, 'Magnet Digital Output');
    command = rootBlock(system, 'MagnetCommand');
    assert(strcmp(parameter(output, 'SourceBlock'), 'arduinolib/Digital Output'), ...
        'Magnet Digital Output must use the Arduino Digital Output block.');
    pin = parameter(output, 'pinNumber');
    assert(strcmp(pin, '11'), 'test_hardware_model_magnet_pin:WrongPin', ...
        'Magnet Digital Output expected pin 11, found "%s".', pin);

    source = [char(command.getAttribute('SID')) '#out:1'];
    destination = [char(output.getAttribute('SID')) '#in:1'];
    lines = system.getElementsByTagName('Line');
    for k = 0:lines.getLength()-1
        line = lines.item(k);
        if line.getParentNode().isSameNode(system) && strcmp(parameter(line, 'Src'), source)
            % The destination can be direct or inside a nested Branch.
            params = line.getElementsByTagName('P');
            for j = 0:params.getLength()-1
                p = params.item(j);
                if strcmp(char(p.getAttribute('Name')), 'Dst') && ...
                        strcmp(char(p.getTextContent()), destination)
                    fprintf('PASS: saved Arduino magnet output on pin 11 with command wiring.\n');
                    return;
                end
            end
        end
    end
    error('test_hardware_model_magnet_pin:MissingWire', ...
        'Missing magnet command wire %s -> %s.', source, destination);
end

function block = rootBlock(system, name)
    blocks = system.getElementsByTagName('Block');
    block = [];
    for k = 0:blocks.getLength()-1
        candidate = blocks.item(k);
        if candidate.getParentNode().isSameNode(system) && ...
                strcmp(char(candidate.getAttribute('Name')), name)
            assert(isempty(block), 'Expected exactly one root block named "%s".', name);
            block = candidate;
        end
    end
    assert(~isempty(block), 'Expected exactly one root block named "%s".', name);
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
