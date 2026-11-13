classdef SimulinkActuator
    % Transport for tunable actuator constants in the deployed external model.
    properties (SetAccess = private)
        model_name = 'SpringMotorModel_1_'
        api
    end
    methods
        function obj = SimulinkActuator(model_name, api)
            if nargin > 0, obj.model_name = char(model_name); end
            if nargin > 1
                obj.api = api;
            else
                obj.api = struct('loaded',@bdIsLoaded,'get',@get_param,'set',@set_param,'wait',@pause);
            end
        end

        function assert_ready(obj)
            model = obj.model_name;
            if ~obj.api.loaded(model)
                error('SimulinkActuator:ModelNotLoaded', 'Model %s must be loaded.', model);
            end
            if ~strcmpi(obj.api.get(model, 'SimulationMode'), 'external')
                error('SimulinkActuator:WrongMode', 'Model %s must use external mode.', model);
            end
            status = obj.api.get(model, 'SimulationStatus');
            % External execution can expose host status 'external' rather than 'running'.
            if ~any(strcmpi(status, {'running','external'}))
                error('SimulinkActuator:ModelNotRunning', ...
                    'Model %s must be active in external mode (SimulationStatus=%s).', model, status);
            end
            if ~strcmpi(obj.api.get(model, 'ExtModeConnected'), 'on')
                error('SimulinkActuator:Disconnected', 'Model %s must be connected to its external target.', model);
            end
            if ~strcmpi(obj.api.get(model, 'ExtModeTargetSimStatus'), 'running')
                error('SimulinkActuator:TargetNotRunning', 'External target for %s must be running.', model);
            end
        end

        function value = read_parameter(obj, block)
            obj.assert_ready();
            value = str2double(obj.api.get([obj.model_name '/' block], 'Value'));
            validateattributes(value, {'numeric'}, {'real','finite','scalar'});
        end

        function write_parameter(obj, block, value)
            obj.assert_ready();
            validateattributes(value, {'numeric'}, {'real','finite','scalar'});
            obj.api.set([obj.model_name '/' block], 'Value', sprintf('%.17g', double(value)));
        end

        function wait(obj, seconds)
            obj.api.wait(seconds);
        end
    end
end
