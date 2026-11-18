function test_cv_tuner_motor_safety()
% Hardware-free end-to-end authorization and shared controller sequencing.
    addpath(fullfile(fileparts(mfilename('fullpath')),'tests','helpers'));
    cfg = ConfigManager('simulation');
    render = BoardController([],cfg,'synthetic');
    render.set_board_colors({'red','empty','empty','empty','empty','empty'});
    bg = render.render_synthetic_board('background',{});
    render.simulation_rotation_residual_deg = 7.25;
    objects = render.get_frame();
    cam = TunerMockCamera(bg);
    ready = true; lose_during_wait = false; close_during_wait = false; reenter = false; events = {}; target = 720.125;
    backend = struct('assert_ready',@assert_ready,'read_parameter',@read_parameter, ...
        'write_parameter',@write_parameter,'wait',@wait_seconds);
    cfg.simulation = false;
    cfg.hardware_timing = struct('rotate_board_ms',17,'move_arm_ms',0);
    controller = BoardController([],cfg,cam,backend);
    events = {}; controller.command_log = {};
    % Existing two-argument inspection must disable even direct motor callback.
    fig = cv_tuner('synthetic');
    cleanup = onCleanup(@close_tuners);
    push('Read Image (Run CV Pipeline)');
    motor = findall(fig,'Text','Move Motor to Selected Object Angle');
    assert(strcmp(motor.Enable,'off'),'Synthetic observations must disable motor action');
    push('Move Motor to Selected Object Angle'); assert(isempty(events));
    close(fig);
    % An explicit live controller does not authorize synthetic camera input.
    fig = cv_tuner('synthetic',[],controller);
    push('Read Image (Run CV Pipeline)'); push('Move Motor to Selected Object Angle');
    assert(isempty(events)); close(fig);
    % Startup camera failure poisons the background until a real recapture.
    cam.fail = true; fig = cv_tuner(cam,[],controller); pause_stream();
    cam.fail = false; cam.frame = objects;
    push('Read Image (Run CV Pipeline)'); push('Move Motor to Selected Object Angle');
    assert(isempty(events)); close(fig);
    timers_before = timerfindall;
    cam.frame = bg; [fig,state] = cv_tuner(cam,[],controller); pause_stream();
    tuner_timer = setdiff(timerfindall,timers_before);
    cam.on_snapshot = @nested_camera_failure;
    push('Capture Background'); cam.frame = objects;
    push('Read Image (Run CV Pipeline)'); push('Move Motor to Selected Object Angle');
    assert(isempty(events),'Nested acquisition failure must poison an in-flight background capture');
    cam.frame = bg; push('Capture Background');
    push('Move Motor to Selected Object Angle'); assert(isempty(events));
    cam.frame = objects; push('Read Image (Run CV Pipeline)');
    assert(~isempty(state.detected_objects),'Fixture must detect an object');
    angle = state.detected_objects(1).angle;
    assert(angle ~= fix(angle),'Fixture must exercise fractional angle');
    reenter = true;
    push('Move Motor to Selected Object Angle');
    reenter = false;
    assert(abs(target-(720.125-angle))<1e-10 && target>360);
    assert(isequal(events,{'write','wait:0.017'}));
    assert(controller.command_log{end}.completed);
    before = numel(events); push('Move Motor to Selected Object Angle');
    assert(numel(events)==before,'Motion must consume observation authorization');
    push('Read Image (Run CV Pipeline)'); push('Move Motor to Selected Object Angle');
    assert(numel(events)==before+2,'Fresh detection after successful motion can reuse the real background');
    % Commands issued by the controller's owning app invalidate tuner angles.
    push('Read Image (Run CV Pipeline)'); controller.rotate_board(.5);
    cb = tuner_timer.TimerFcn; cb(tuner_timer,[]);
    motor = findall(fig,'Text','Move Motor to Selected Object Angle');
    assert(strcmp(motor.Enable,'off'));
    assert(contains(findall(fig,'Tag','motorStatus').Text,'controller moved'));
    before = numel(events);
    push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    % Read failures and stream failures invalidate a previously valid selection.
    for action = {'read','stream','background'}
        cam.frame = bg; push('Capture Background');
        cam.frame = objects; push('Read Image (Run CV Pipeline)');
        cam.fail = true;
        if strcmp(action{1},'stream')
            cb = tuner_timer.TimerFcn;
            push('Resume Stream'); stop(tuner_timer); cb(tuner_timer,[]); push('Pause Stream');
        elseif strcmp(action{1},'read')
            push('Read Image (Run CV Pipeline)');
        else
            push('Capture Background');
        end
        cam.fail = false;
        if strcmp(action{1},'stream')
            push('Resume Stream'); stop(tuner_timer); cb(tuner_timer,[]); push('Pause Stream');
        end
        push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    end
    cam.frame = bg(1:end-1,:,:); push('Capture Background');
    cam.frame = objects(1:end-1,:,:); push('Read Image (Run CV Pipeline)');
    push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    cam.frame = bg; push('Capture Background');
    cam.frame = objects; push('Read Image (Run CV Pipeline)');
    % Invalid RGB data cannot preserve the previous real selection.
    cam.frame = nan(size(objects)); push('Read Image (Run CV Pipeline)');
    push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    cam.frame = bg; push('Capture Background'); cam.frame = objects;
    % Both callback edits and programmatic edits invalidate calibration snapshots.
    for tag = {'iouThreshold','referenceAngle'}
        push('Read Image (Run CV Pipeline)');
        field = findall(fig,'Tag',tag{1}); old = field.Value;
        if strcmp(tag{1},'iouThreshold'), field.Value = mod(old+.1,1); else, field.Value = old+1; end
        push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
        field.ValueChangedFcn(field,[]);
        push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
        field.Value = old; field.ValueChangedFcn(field,[]);
    end
    push('Read Image (Run CV Pipeline)'); push('Colors / Save');
    popup = findall(groot,'Tag','cvTunerColors'); colors = findall(popup,'Tag','canonicalColors');
    old = colors.Data{1,2}; colors.Data{1,2} = mod(old+1,256);
    colors.CellEditCallback(colors,[]);
    push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    colors.Data{1,2} = old; colors.CellEditCallback(colors,[]); close(popup);
    push('Read Image (Run CV Pipeline)');
    field = findall(fig,'Tag','areaMin'); field.Value = 1e9; field.ValueChangedFcn(field,[]);
    push('Read Image (Run CV Pipeline)');
    push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    field.Value = 0; field.ValueChangedFcn(field,[]);
    push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    push('Read Image (Run CV Pipeline)'); ready = false;
    push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    ready = true; push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    cam.frame = bg; push('Capture Background'); cam.frame = objects;
    push('Read Image (Run CV Pipeline)'); lose_during_wait = true;
    rotation = controller.cumulative_rotation; push('Move Motor to Selected Object Angle');
    assert(numel(events)==before+2 && controller.cumulative_rotation==rotation);
    assert(~controller.command_log{end}.completed && controller.command_log{end}.write_issued);
    assert(contains(findall(fig,'Tag','motorStatus').Text,'failed'));
    close(fig); ready = true; lose_during_wait = false;
    cfg.simulation = true; simulated = BoardController([],cfg,'synthetic',backend);
    BoardController.active_instance(controller); % Unrelated live singleton must never be selected.
    cam.frame = bg; fig = cv_tuner(cam); pause_stream();
    cam.frame = objects; push('Read Image (Run CV Pipeline)');
    before = numel(events); push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    close(fig);
    cam.frame = bg; fig = cv_tuner(cam,[],simulated); pause_stream();
    cam.frame = objects; push('Read Image (Run CV Pipeline)');
    before = numel(events); push('Move Motor to Selected Object Angle'); assert(numel(events)==before);
    close(fig);
    cam.frame = bg; fig = cv_tuner(cam,[],controller); pause_stream();
    cam.frame = objects; push('Read Image (Run CV Pipeline)');
    close_during_wait = true; push('Move Motor to Selected Object Angle');
    assert(~isvalid(fig) && controller.command_log{end}.completed);
    close_during_wait = false;
    test_struct_camera_safety();
    BoardController.active_instance([]);
    fprintf('test_cv_tuner_motor_safety: all safety assertions passed.\n');

    function test_struct_camera_safety()
        struct_frame = bg;
        struct_fail = true;
        struct_hook = [];
        struct_calls = 0;
        timers_before = timerfindall;
        fig = cv_tuner(struct('snapshot', @struct_snapshot), [], controller);
        stream = setdiff(timerfindall, timers_before);
        fixture_cleanup = onCleanup(@() close_struct_tuner(fig, stream));
        stop(stream);
        assert(isscalar(stream), 'The struct-camera tuner must have one timer');

        commands_before = numel(controller.command_log);
        events_before = numel(events);
        struct_fail = false;
        struct_frame = objects;
        stream.TimerFcn(stream, []);
        push('Read Image (Run CV Pipeline)');
        assert_blocked('Live recovery and Read Image must leave the startup placeholder unauthorized');

        struct_frame = bg;
        push('Capture Background');
        assert_blocked('Real recapture must require a fresh Read Image');
        struct_frame = objects;
        push('Read Image (Run CV Pipeline)');
        assert_motor_enabled();
        push('Move Motor to Selected Object Angle');
        assert(numel(controller.command_log) == commands_before + 1 && ...
            numel(events) == events_before + 2, 'Real recapture and read must authorize one command');
        commands_before = numel(controller.command_log);
        events_before = numel(events);

        actions = {@() stream.TimerFcn(stream, []), ...
            @() push('Read Image (Run CV Pipeline)'), @() push('Capture Background')};
        for k = 1:numel(actions)
            qualify();
            struct_fail = true;
            actions{k}();
            struct_fail = false;
            assert_blocked('A failed struct snapshot must consume prior authorization');
            struct_frame = objects;
            stream.TimerFcn(stream, []);
            push('Read Image (Run CV Pipeline)');
            assert_blocked('Camera recovery must still require real background recapture');
        end

        outer_actions = {'Capture Background', 'Read Image (Run CV Pipeline)'};
        inner_actions = fliplr(outer_actions);
        outer_frames = {bg, objects};
        for k = 1:numel(outer_actions)
            qualify();
            inner_action = inner_actions{k};
            struct_hook = @() fail_nested_snapshot(inner_action);
            struct_frame = outer_frames{k};
            calls_before = struct_calls;
            push(outer_actions{k});
            assert(struct_calls == calls_before + 2, 'Exercise both outer and nested snapshots');
            assert_blocked('A nested snapshot failure must invalidate the outer acquisition');
            struct_frame = objects;
            push('Read Image (Run CV Pipeline)');
            assert_blocked('A fresh read alone must not restore background provenance');
        end
        clear fixture_cleanup;

        function frame = struct_snapshot()
            struct_calls = struct_calls + 1;
            if struct_fail
                error('TunerTest:CameraDisconnected', 'struct camera disconnected');
            end
            frame = struct_frame;
            hook = struct_hook;
            struct_hook = [];
            if ~isempty(hook), hook(); end
        end

        function fail_nested_snapshot(action)
            struct_fail = true;
            push(action);
            struct_fail = false;
        end

        function qualify()
            struct_frame = bg;
            push('Capture Background');
            struct_frame = objects;
            push('Read Image (Run CV Pipeline)');
            assert_motor_enabled();
        end

        function assert_motor_enabled()
            button = findall(fig, 'Text', 'Move Motor to Selected Object Angle');
            assert(strcmp(button.Enable, 'on'), 'Real camera fixture must qualify for motion');
        end

        function assert_blocked(reason)
            button = findall(fig, 'Text', 'Move Motor to Selected Object Angle');
            assert(strcmp(button.Enable, 'off'), reason);
            push('Move Motor to Selected Object Angle');
            assert(numel(controller.command_log) == commands_before && ...
                numel(events) == events_before, reason);
        end
    end

    function push(text)
        button = findall(fig,'Text',text); assert(isscalar(button));
        button.ButtonPushedFcn(button,[]);
    end
    function pause_stream()
        push('Pause Stream');
    end
    function nested_camera_failure()
        cam.fail = true; push('Read Image (Run CV Pipeline)'); cam.fail = false;
    end
    function assert_ready()
        if ~ready, error('TunerTest:NotReady','model disconnected'); end
    end
    function value = read_parameter(~)
        value = target;
    end
    function write_parameter(block,value)
        if strcmp(block,'Constant1'), target = value; end
        events{end+1} = 'write';
    end
    function wait_seconds(seconds)
        events{end+1} = sprintf('wait:%g',seconds);
        if reenter
            push('Read Image (Run CV Pipeline)'); push('Capture Background');
            push('Move Motor to Selected Object Angle');
        end
        if lose_during_wait, ready = false; end
        if close_during_wait, close(fig); end
    end
end

function close_tuners()
    close(findall(groot,'Type','figure','Name','Computer Vision Tuner'));
end

function close_struct_tuner(fig, stream)
    if isvalid(fig), close(fig); end
    stream = stream(isvalid(stream));
    if ~isempty(stream), delete(stream); end
end
