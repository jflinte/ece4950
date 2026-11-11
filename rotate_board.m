function rotate_board(angle_deg, controller)
% ROTATE_BOARD External hardware function to rotate the turntable board by angle_deg.
% Delegates to the provided or active BoardController instance, or prints to terminal.
    if nargin >= 2 && ~isempty(controller) && isa(controller, 'BoardController')
        controller.rotate_board(angle_deg);
        return;
    end
    inst = BoardController.active_instance();
    if ~isempty(inst) && isvalid(inst)
        inst.rotate_board(angle_deg);
    else
        fprintf('[HARDWARE] rotate_board(%d°)\n', round(double(angle_deg)));
    end
end
