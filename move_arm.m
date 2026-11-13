function move_arm(position, controller)
% MOVE_ARM External hardware function to move the magnetic arm 'up' or 'down'.
% Delegates to the provided or active BoardController instance, or prints to terminal.
    if nargin < 1, position = 'up'; end
    if nargin >= 2 && ~isempty(controller) && isa(controller, 'BoardController')
        controller.move_arm(position);
        return;
    end
    inst = BoardController.active_instance();
    if ~isempty(inst) && isvalid(inst)
        inst.move_arm(position);
    else
        if isnumeric(position)
            fprintf('[HARDWARE] move_arm(%.17g)\n', position);
        else
            fprintf('[HARDWARE] move_arm(%s)\n', lower(strtrim(char(position))));
        end
    end
end

