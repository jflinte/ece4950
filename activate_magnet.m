function activate_magnet(state, controller)
% ACTIVATE_MAGNET External hardware function to turn the electromagnet on or off.
% Delegates to the provided or active BoardController instance, or prints to terminal.
    if nargin >= 2 && ~isempty(controller) && isa(controller, 'BoardController')
        controller.activate_magnet(state);
        return;
    end
    inst = BoardController.active_instance();
    if ~isempty(inst) && isvalid(inst)
        inst.activate_magnet(state);
    else
        if islogical(state) || isnumeric(state)
            lbl = 'off';
            if logical(state), lbl = 'on'; end
        else
            lbl = lower(strtrim(char(state)));
        end
        fprintf('[HARDWARE] activate_magnet(%s)\n', lbl);
    end
end
