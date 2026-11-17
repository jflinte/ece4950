classdef CancellationTestRig < AlignmentTestRig
    properties
        boundary_callback = []
    end
    methods
        function frame = get_frame(obj,varargin)
            frame = get_frame@AlignmentTestRig(obj,varargin{:});
            if ~isempty(obj.boundary_callback), obj.boundary_callback('capture'); end
        end
        function rotate_board(obj,delta)
            rotate_board@AlignmentTestRig(obj,delta);
            if ~isempty(obj.boundary_callback), obj.boundary_callback('rotate'); end
        end
        function move_arm(obj,state)
            move_arm@AlignmentTestRig(obj,state);
            if ~isempty(obj.boundary_callback), obj.boundary_callback(['arm:',state]); end
        end
        function activate_magnet(obj,state)
            activate_magnet@AlignmentTestRig(obj,state);
            if ~isempty(obj.boundary_callback), obj.boundary_callback(['magnet:',state]); end
        end
    end
end
