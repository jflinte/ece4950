function test_hardware_controls(scope)
% Hardware-free integration tests for controller state, writes, and sequencing.
% Pass 'startup' or 'magnet' to run the corresponding regression in isolation.
    events = {}; params = struct('Constant1', 120, 'Constant2', 0, 'MagnetCommand', 0);
    readiness = 'ready'; fail_write = false; fail_read = false;
    fail_wait = false; lose_during_wait = false; reenter = false;
    fail_rotation_write = false;
    backend = struct('assert_ready', @assert_ready, 'read_parameter', @read_parameter, ...
        'write_parameter', @write_parameter, 'wait', @wait_seconds);
    cfg = ConfigManager('simulation');
    cfg.simulation_timing = struct('rotate_board_ms',0,'move_arm_ms',0,'activate_magnet_ms',0);
    cfg.simulation = false;
    cam = struct('snapshot', @() uint8(zeros(2,2,3)));
    if nargin < 1 || ~strcmp(scope, 'magnet')
        assert_startup();
        if nargin >= 1 && strcmp(scope, 'startup'), return; end
    end

    magnet_cfg = ConfigManager('hardware');
    raw = jsondecode(fileread(magnet_cfg.config_file));
    expected_wait = sprintf('wait:%.15g', raw.hardware_timing.activate_magnet_ms / 1000);
    magnet_controller = BoardController([], magnet_cfg, cam, backend);
    events = {};
    activate_magnet('on', magnet_controller);
    assert(magnet_controller.is_magnet_on);
    activate_magnet('off', magnet_controller);
    assert(~magnet_controller.is_magnet_on);
    assert(isequal(events, {'write:MagnetCommand:1', expected_wait, ...
        'write:MagnetCommand:0', expected_wait}));
    magnet_cfg.hardware_timing.activate_magnet_ms = 0;
    events = {};
    activate_magnet('on', magnet_controller);
    assert(isequal(events, {'write:MagnetCommand:1'}));
    fprintf('test_hardware_controls: magnet timing assertions passed.\n');
    if nargin >= 1 && strcmp(scope, 'magnet'), return; end

    % The saved neutral demands match initial controller commanded state.
    % Keep the nonzero-target accumulation fixture below independently.
    events = {}; params = struct('Constant1', 0, 'Constant2', 10, 'MagnetCommand', 0);
    neutral = BoardController([], cfg, cam, backend);
    assert(neutral.cumulative_rotation == 0 && params.Constant1 == 0);
    assert(~neutral.is_magnet_on && params.MagnetCommand == 0);
    assert(strcmp(neutral.arm_position, 'up') && neutral.arm_angle_deg == 10);
    assert(params.Constant2 == 10);
    assert(isequal(events, {'write:Constant2:10', 'wait:0.3'}));

    events = {}; params = struct('Constant1', 120, 'Constant2', 0, 'MagnetCommand', 0);
    c = BoardController([], cfg, cam, backend);
    assert(params.Constant2 == cfg.arm_thresholds.up_deg);
    assert(isequal(events, {'write:Constant2:10', 'wait:0.3'}));
    events = {};
    c.rotate_board(60); c.rotate_board(-30); c.rotate_board(240.125); c.rotate_board(-400.25);
    assert(abs(params.Constant1 + 10.125) < 1e-12, 'Targets must accumulate without wrap/rounding');
    assert(numel(events)==8 && strcmp(events{2},'wait:0.3'));
    c.move_arm('down'); assert(params.Constant2 == 98);
    c.move_arm(42.25); assert(params.Constant2 == 42.25 && isnumeric(c.arm_position));
    c.move_arm(); assert(params.Constant2 == 10);
    c.activate_magnet('on'); assert(params.MagnetCommand == 1 && c.is_magnet_on);
    c.activate_magnet(false); assert(params.MagnetCommand == 0 && ~c.is_magnet_on);
    for bad = {'stopped','paused','disconnected','wrong-mode','unloaded'}
        readiness = bad{1}; before = numel(events); log_before = numel(c.command_log);
        rotation_before = c.cumulative_rotation;
        must_fail(@() c.rotate_board(1)); must_fail(@() c.move_arm('down')); must_fail(@() c.activate_magnet('on'));
        assert(numel(events)==before && numel(c.command_log)==log_before);
        assert(c.cumulative_rotation == rotation_before && strcmp(c.arm_position,'up') && ~c.is_magnet_on);
    end
    readiness = 'ready'; fail_write = true; before = numel(events); log_before = numel(c.command_log);
    must_fail(@() c.rotate_board(1)); assert(numel(events)==before && numel(c.command_log)==log_before);
    fail_write = false; lose_during_wait = true;
    before_rotation = c.cumulative_rotation; must_fail(@() c.rotate_board(1));
    assert(c.cumulative_rotation == before_rotation);
    assert(c.command_log{end}.write_issued && ~c.command_log{end}.completed);
    readiness = 'ready'; lose_during_wait = false;
    fail_read = true; before = numel(events); must_fail(@() c.rotate_board(1));
    assert(numel(events)==before); fail_read = false;
    fail_wait = true; before = c.arm_position; must_fail(@() c.move_arm('down'));
    assert(isequal(c.arm_position,before) && c.command_log{end}.write_issued && ~c.command_log{end}.completed);
    fail_wait = false;
    reenter = true; c.move_arm('up'); reenter = false;
    cfg.hardware_timing.rotate_board_ms = 17;
    cfg.hardware_timing.move_arm_ms = 29;
    cfg.hardware_timing.activate_magnet_ms = 0;
    events = {};
    c.rotate_board(2); c.move_arm('down'); c.activate_magnet(1);
    assert(isequal(events, {'write:Constant1:-7.125','wait:0.017', ...
        'write:Constant2:98','wait:0.029','write:MagnetCommand:1'}));
    cfg.hardware_timing.rotate_board_ms = 0;
    cfg.hardware_timing.move_arm_ms = 0;
    events = {};
    c.move_arm('up'); c.rotate_board(0); assert(numel(events)==2);
    for bad = {NaN, Inf, [1 2], -1, 181, 'sideways', {10}}
        must_fail(@() c.move_arm(bad{1}));
    end
    for bad = {NaN, Inf, [1 2], '60', {1}, 1i}
        must_fail(@() c.rotate_board(bad{1}));
    end
    for bad = {NaN, Inf, [1 0], 2, 'oops', {true}, 1i}
        must_fail(@() c.activate_magnet(bad{1}));
    end
    params.Constant1 = NaN; before = numel(events); must_fail(@() c.rotate_board(2)); assert(numel(events)==before);
    params.Constant1 = 120;
    move_arm(36.5,c); assert(params.Constant2==36.5);
    rotate_board(.5,c); assert(params.Constant1==120.5);
    activate_magnet('off',c); assert(params.MagnetCommand==0);
    move_arm(); assert(params.Constant2==10);
    cfg.arm_thresholds = struct('up_deg',23,'down_deg',117);
    custom_live = BoardController([],cfg,cam,backend);
    assert(params.Constant2==23 && custom_live.arm_angle_deg==23);
    cfg.simulation = true; cfg.arm_thresholds = struct('up_deg',23,'down_deg',117);
    events = {}; s = BoardController([],cfg,'synthetic',backend);
    assert(s.arm_angle_deg == 23 && strcmp(s.arm_position,'up'));
    s.set_board_colors({'red','empty','black','blue','green','yellow'});
    s.move_arm(60); s.activate_magnet('on'); assert(strcmp(s.held_washer,'empty'));
    s.move_arm(117); assert(strcmp(s.held_washer,'red') && strcmp(s.arm_position,'down'));
    s.move_arm(23); s.activate_magnet('off'); assert(strcmp(s.held_washer,'empty'));
    move_arm('down',s); activate_magnet('on',s); assert(strcmp(s.held_washer,'red'));
    move_arm(); assert(strcmp(s.arm_position,'up'));
    rotate_board(60); assert(s.cumulative_rotation==60 && isempty(events));
    % A single one-second interval leaves broad scheduling tolerance while
    % rejecting the previous two-second double wait.
    cfg.simulation_timing.activate_magnet_ms = 1000;
    started = tic;
    s.activate_magnet('off');
    elapsed = toc(started);
    assert(elapsed >= 0.9 && elapsed < 1.8, ...
        'One 1000 ms simulated magnet command took %.3f seconds; expected a single wait.',elapsed);
    cfg.simulation_timing.activate_magnet_ms = 0;
    BoardController.active_instance([]);
    evalc('move_arm(); rotate_board(.25); activate_magnet(''off'');');
    % Exercise production readiness predicates with a model API, never hardware.
    model_loaded = true;
    model_params = struct('SimulationMode','external','SimulationStatus','running', ...
        'ExtModeConnected','on','ExtModeTargetSimStatus','running');
    model_api = struct('loaded',@is_model_loaded,'get',@model_get, ...
        'set',@model_set,'wait',@wait_seconds);
    transport = SimulinkActuator('test_model',model_api);
    transport.assert_ready();
    % A connected, running external target can report host status 'external'.
    model_params.SimulationStatus = 'external';
    transport.assert_ready();
    for status = {'stopped','paused','initializing'}
        model_params.SimulationStatus = status{1};
        must_fail(@() transport.assert_ready());
    end
    model_params.SimulationStatus = 'external';
    for field = {'SimulationMode','SimulationStatus','ExtModeConnected','ExtModeTargetSimStatus'}
        key = field{1}; original = model_params.(key); model_params.(key) = 'invalid';
        must_fail(@() transport.assert_ready()); model_params.(key) = original;
    end
    model_loaded = false; must_fail(@() transport.assert_ready()); model_loaded = true;
    model_params.Constant1 = '120.125';
    assert(transport.read_parameter('Constant1') == 120.125);
    transport.write_parameter('Constant1',123.12345678901234);
    assert(str2double(model_params.Constant1) == 123.12345678901234);
    % Initial +/-25 degree poses need opposite relative corrections. Trace
    % fractional final corrections through the real transport serialization:
    % camera/reference wrapping must never wrap the absolute motor target.
    correction_cfg = ConfigManager('simulation');
    correction_cfg.simulation = false;
    correction_cfg.hardware_timing = struct('rotate_board_ms',0,'move_arm_ms',0);
    correction_controller = BoardController([],correction_cfg,cam,transport);
    for pose_sign = [-1 1]
        initial_target = -pose_sign * 355.1234567890123;
        model_params.Constant1 = sprintf('%.17g',initial_target);
        corrections = -pose_sign * [10 10 4.75 0.25];
        expected_target = initial_target;
        for correction = corrections
            correction_controller.rotate_board(correction);
            expected_target = expected_target + correction;
            actual_target = str2double(model_params.Constant1);
            assert(actual_target == expected_target, ...
                'Each fractional correction must preserve the absolute target without rounding.');
            assert(correction_controller.command_log{end}.value == correction);
        end
        assert(abs(expected_target) > 360 && sign(expected_target) == -pose_sign, ...
            'Positive and negative motor targets must remain unwrapped beyond a full turn.');
        assert(sum(corrections) == -pose_sign * 25);
    end
    model_params.ExtModeConnected = 'off'; before = model_params.Constant1;
    must_fail(@() transport.write_parameter('Constant1',1)); assert(strcmp(before,model_params.Constant1));
    fprintf('test_hardware_controls: all command assertions passed.\n');

    function assert_startup()
        previous = BoardController.active_instance();
        restore_active = onCleanup(@() BoardController.active_instance(previous));
        startup_cam = struct('snapshot', @capture_startup_background);
        events = {}; params = struct('Constant1', 120, 'Constant2', 98, 'MagnetCommand', 1);
        fail_read = true;
        controller = BoardController([], cfg, startup_cam, backend, true);
        fail_read = false;
        assert(isequal(events, {'write:Constant2:10', 'wait:0.3', ...
            'write:Constant1:0', 'wait:0.3', 'capture'}));
        assert(controller.cumulative_rotation == 0 && params.Constant1 == 0);
        assert(params.MagnetCommand == 1 && isequal(controller.background_frame, uint8(zeros(2,2,3))));

        events = {}; params.Constant1 = -90;
        fail_rotation_write = true;
        try
            BoardController([], cfg, startup_cam, backend, true);
            error('Fixture:MissingStartupFailure', 'Expected the startup rotation write to fail.');
        catch ME
            assert(strcmp(ME.identifier, 'BoardController:HardwareCommandFailed'));
            assert(contains(ME.message, 'Constant1') && strcmp(ME.cause{1}.identifier, 'Fixture:WriteFailure'));
        end
        fail_rotation_write = false;
        assert(isequal(events, {'write:Constant2:10', 'wait:0.3'}));
        assert(params.Constant1 == -90 && BoardController.active_instance() == controller);

        events = {};
        standalone = BoardController([], cfg, startup_cam, backend);
        assert(isequal(events, {'write:Constant2:10', 'wait:0.3', 'capture'}));
        assert(standalone.cumulative_rotation == 0 && params.Constant1 == -90);

        events = {};
        simulated = BoardController([], cfg, 'synthetic', backend, true);
        assert(simulated.cumulative_rotation == 0 && simulated.simulation_rotation_residual_deg == 0);
        assert(isempty(simulated.command_log) && isempty(events));
        assert(isequal(sort(simulated.world_slots), sort(simulated.game_state.default_color_pool)));
        fprintf('test_hardware_controls: startup rotation assertions passed.\n');
    end

    function assert_ready()
        if ~strcmp(readiness,'ready'), error('Fixture:NotReady','Model is %s',readiness); end
    end
    function value = read_parameter(block)
        if fail_read, error('Fixture:ReadFailure','Read failed'); end
        value = params.(block);
    end
    function write_parameter(block,value)
        if fail_write || (fail_rotation_write && strcmp(block, 'Constant1'))
            error('Fixture:WriteFailure','Write failed');
        end
        params.(block) = value;
        events{end+1} = sprintf('write:%s:%.15g',block,value);
    end
    function frame = capture_startup_background()
        events{end+1} = 'capture';
        frame = uint8(zeros(2,2,3));
    end
    function wait_seconds(seconds)
        events{end+1} = sprintf('wait:%.15g',seconds);
        if fail_wait, error('Fixture:WaitFailure','Wait failed'); end
        if reenter, must_fail(@() c.activate_magnet('on')); end
        if lose_during_wait, readiness = 'disconnected'; end
    end
    function value = is_model_loaded(~)
        value = model_loaded;
    end
    function value = model_get(path,key)
        if strcmp(key,'Value'), [~,key] = fileparts(path); end
        value = model_params.(key);
    end
    function model_set(path,~,value)
        [~,key] = fileparts(path); model_params.(key) = value;
    end
end

function must_fail(f)
    failed = false;
    try
        f();
    catch
        failed = true;
    end
    assert(failed,'Expected command rejection');
end
