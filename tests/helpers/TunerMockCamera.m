classdef TunerMockCamera < handle
    properties
        frame
        fail = false
        on_snapshot = []
    end
    methods
        function obj = TunerMockCamera(frame)
            obj.frame = frame;
        end
        function frame = snapshot(obj)
            if obj.fail, error('TunerTest:CameraDisconnected','camera disconnected'); end
            frame = obj.frame;
            hook = obj.on_snapshot; obj.on_snapshot = [];
            if ~isempty(hook), hook(); end
        end
    end
end
