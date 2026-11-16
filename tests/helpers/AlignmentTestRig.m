classdef AlignmentTestRig < handle
    % Deterministic camera/actuator double; never connects to hardware.
    properties
        is_simulation = true
        background_frame = []
        colors = {'empty','red','blue','green','yellow','black'}
        offset_deg = 0
        positive_error_deg = 0
        negative_error_deg = 0
        camera_offset_deg = 0
        event_log = {}
        rotations = []
        captures = 0
        held_washer = 'empty'
        arm_position = 'up'
        is_magnet_on = false
        invalid_when_held = false
        fail_capture = false
        fail_rotation = false
        fail_rotation_number = Inf
        fail_capture_number = Inf
        landmark_deviation_deg = 0
        fail_drop_verification = false
        stuck = false
    end
    methods
        function frame = get_frame(obj, varargin)
            if obj.fail_capture || obj.captures+1 == obj.fail_capture_number
                error('AlignmentTest:Camera','Camera failed.');
            end
            obj.captures = obj.captures + 1;
            obj.event_log{end+1} = 'capture';
            frame = struct('colors',{obj.colors}, ...
                'offset',obj.offset_deg+obj.camera_offset_deg,'id',obj.captures);
        end
        function rotate_board(obj, delta)
            if obj.fail_rotation || numel(obj.rotations)+1 == obj.fail_rotation_number
                error('AlignmentTest:Motor','Motor failed.');
            end
            obj.event_log{end+1} = 'rotate';
            obj.rotations(end+1) = delta;
            if obj.stuck, return; end
            bias = 0;
            if delta > 20, bias = obj.positive_error_deg; end
            if delta < -20, bias = obj.negative_error_deg; end
            obj.offset_deg = obj.offset_deg + delta + bias;
        end
        function move_arm(obj, state)
            obj.event_log{end+1} = ['arm:',state];
            obj.arm_position = state;
            if strcmp(state,'down')
                % Distance to the nearest slot lattice, independent of sign.
                residual = mod(obj.offset_deg+30,60)-30;
                assert(abs(residual) <= 2+1e-8,'AlignmentTest:UnsafeDescent', ...
                    'Arm descended outside the physical tolerance.');
            end
        end
        function activate_magnet(obj,state)
            obj.event_log{end+1} = ['magnet:',state];
            obj.is_magnet_on = strcmp(state,'on');
            angles = mod((0:5)*60+obj.offset_deg+180,360)-180;
            [~,slot] = min(abs(angles));
            if obj.is_magnet_on
                obj.held_washer = obj.colors{slot}; obj.colors{slot} = 'empty';
            else
                obj.colors{slot} = obj.held_washer; obj.held_washer = 'empty';
            end
        end
        function m = measure_alignment(obj,frame,~,expected,nominal)
            valid = isequal(expected,frame.colors) && any(~strcmp(expected,'empty'));
            if obj.invalid_when_held && ~strcmp(obj.held_washer,'empty'), valid = false; end
            residual = mod(frame.offset-nominal+180,360)-180;
            m = struct('valid',valid,'residual_deg',residual, ...
                'max_abs_residual_deg',abs(residual)+obj.landmark_deviation_deg, ...
                'matched_count',nnz(~strcmp(expected,'empty')),'reason','test mismatch', ...
                'valid_washers',[]);
            if valid, obj.event_log{end+1} = 'measure:valid';
            else, obj.event_log{end+1} = 'measure:invalid'; end
        end
        function [ok,color,slots,washers] = verify_slot_at_zero(obj,frame,~,expected,~)
            obj.event_log{end+1} = 'postcheck';
            [slots,washers] = obj.read_board(frame,[],true);
            color = slots{1}; ok = strcmp(color,expected);
            if ~ok || (obj.fail_drop_verification && ~strcmp(expected,'empty'))
                error('VisionSystem:VerificationFailed','Injected postcondition failure.');
            end
        end
        function [slots,washers,rejected,imgs] = read_board(~,frame,~,~)
            slots = circshift(frame.colors,round(frame.offset/60));
            washers = []; rejected = []; imgs = [];
        end
    end
end
