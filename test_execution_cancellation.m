function test_execution_cancellation
% Deterministic operation boundaries; never connects to hardware.
    helpers = fullfile(fileparts(mfilename('fullpath')),'tests','helpers');
    addpath(helpers); restore_path = onCleanup(@() rmpath(helpers)); %#ok<NASGU>
    cfg = ConfigManager(struct()); rig = CancellationTestRig();
    ex = MoveExecutor(rig,rig,[],cfg);
    initial = rig.colors; desired = initial; desired([1,2]) = desired([2,1]);
    cb = struct('current_pos',2,'target_pos',1,'washer','red');
    res = struct('steps',struct('cost_breakdown',cb),'reference_washer','red');
    report = ex.execute_solution(res,initial,desired);
    assert(report.transfers_executed == 1 && isequal(report.final_slot_colors,desired));
    total_boundaries = rig.captures + numel(rig.rotations) + 6;
    for boundary = 1:total_boundaries
        cfg = ConfigManager(struct()); rig = CancellationTestRig();
        ex = MoveExecutor(rig,rig,[],cfg); before = cfg.rotation_alignment;
        seen = 0; stopped_events = {}; stopped_state = {}; stopped_captures = 0;
        rig.boundary_callback = @cancelAtBoundary;
        caught = '';
        try, ex.execute_solution(res,initial,desired); catch ME, caught = ME.identifier; end
        assert(strcmp(caught,'MoveExecutor:Cancelled'),'Cancellation must abort at operation %d, got %s',boundary,caught);
        assert(isequal(rig.event_log,stopped_events),'Operation followed cancellation');
        assert(rig.captures == stopped_captures,'Capture followed cancellation');
        assert(isequal({rig.arm_position,rig.is_magnet_on,rig.held_washer},stopped_state));
        assert(isequal(cfg.rotation_alignment,before),'Cancelled transfer learned biases');
        caught = '';
        try, ex.execute_solution(res,initial,desired); catch ME, caught = ME.identifier; end
        assert(strcmp(caught,'MoveExecutor:Cancelled') && isequal(rig.event_log,stopped_events));
    end
    boundary = 2; seen = 0; rig = CancellationTestRig(); rig.offset_deg = 25;
    cfg = ConfigManager(struct()); ex = MoveExecutor(rig,rig,[],cfg);
    rig.boundary_callback = @cancelAtBoundary;
    caught = '';
    try, ex.execute_solution(res,initial,desired); catch ME, caught = ME.identifier; end
    assert(strcmp(caught,'MoveExecutor:Cancelled') && isequal(rig.rotations,-10));
    assert(rig.captures == 1 && isequal(rig.event_log,stopped_events));
    rig = CancellationTestRig(); cfg = ConfigManager(struct());
    ex = MoveExecutor(rig,rig,[],cfg); ex.frame_update_callback = @cancelAtBoundary;
    boundary = 1; seen = 0; rig.boundary_callback = [];
    caught = '';
    try, ex.execute_solution(res,initial,desired); catch ME, caught = ME.identifier; end
    assert(strcmp(caught,'MoveExecutor:Cancelled') && isequal(rig.event_log,stopped_events));
    for retry_case = 1:2
        rig = CancellationTestRig();
        ex = MoveExecutor(rig,rig,[],ConfigManager(struct()));
        if retry_case == 1
            % Cancel during the fresh pose check before restoring the magnet.
            rig.missed_pickups = 1;
        else
            % Cancel during the first fresh-frame check for a missed detection.
            rig.omitted_slot_by_capture = [0 0 3];
        end
        rig.boundary_callback = @cancelOnFourthCapture;
        caught = '';
        try
            ex.perform_single_transfer(2,1,'red',0,[],rig.colors);
        catch ME
            caught = ME.identifier;
        end
        assert(strcmp(caught,'MoveExecutor:Cancelled') && isequal(rig.event_log,stopped_events));
        assert(rig.captures == 4 && nnz(strcmp(rig.event_log,'arm:down')) == 1);
        assert(rig.is_magnet_on && isequal(rig.rotations,-60));
    end
    % Hardware-mode bias persistence is blocked after post-drop cancellation.
    cfg = ConfigManager(struct()); cfg.simulation = false;
    calibration = [tempname,'.json'];
    copyfile('configs/app/config_simulation.json',calibration);
    remove_calibration = onCleanup(@() delete(calibration)); %#ok<NASGU>
    cfg.config_file = calibration; original_file = fileread(calibration);
    before = cfg.rotation_alignment;
    rig = CancellationTestRig(); rig.is_simulation = false;
    rig.negative_error_deg = -.5;
    ex = MoveExecutor(rig,rig,[],cfg); ex.frame_update_callback = @cancelAtDrop;
    caught = '';
    try, ex.execute_solution(res,initial,desired); catch ME, caught = ME.identifier; end
    assert(strcmp(caught,'MoveExecutor:Cancelled'));
    assert(isequal(cfg.rotation_alignment,before) && strcmp(fileread(calibration),original_file));
    % Real controller: a cancellation inside its wait completes exactly that
    % issued command, log entry, and arm state, then prevents magnet-on.
    cfg = ConfigManager(struct()); rig = CancellationTestRig();
    cfg.hardware_timing = struct('rotate_board_ms',1,'move_arm_ms',1);
    writes = {};
    backend = struct('assert_ready',@() [],'read_parameter',@(~) 0, ...
        'write_parameter',@write_parameter,'wait',@wait_seconds);
    bc = BoardController([],cfg,'synthetic',backend);
    bc.is_simulation = false; bc.cam = struct('snapshot',@() rig.get_frame());
    ex = MoveExecutor(bc,rig,[],cfg);
    caught = '';
    try, ex.perform_single_transfer(2,1,'red',0,[],rig.colors); catch ME, caught = ME.identifier; end
    assert(strcmp(caught,'MoveExecutor:Cancelled'));
    assert(numel(writes)==1 && strcmp(writes{1},'Constant1'));
    assert(numel(bc.command_log)==1 && bc.command_log{1}.completed);
    assert(bc.cumulative_rotation==300 && ~bc.is_magnet_on && strcmp(bc.arm_position,'up'));
    assert(rig.captures==1,'No capture may follow a cancelled wait');
    fprintf('test_execution_cancellation: all boundary assertions passed.\n');

    function cancelAtDrop(varargin)
        if ~rig.is_magnet_on && strcmp(rig.event_log{end},'postcheck')
            ex.request_cancel();
        end
    end
    function cancelOnFourthCapture(operation)
        if strcmp(operation,'capture') && rig.captures == 4
            ex.request_cancel();
            stopped_events = rig.event_log;
        end
    end
    function write_parameter(block,~)
        writes{end+1} = block;
    end
    function wait_seconds(~)
        assert(~bc.command_log{end}.completed,'Wait must occur before completion');
        ex.request_cancel();
    end
    function cancelAtBoundary(varargin)
        seen = seen + 1;
        if seen ~= boundary, return; end
        ex.request_cancel(); ex.request_cancel();
        stopped_events = rig.event_log; stopped_captures = rig.captures;
        stopped_state = {rig.arm_position,rig.is_magnet_on,rig.held_washer};
        if isempty(rig.boundary_callback)
            error('CancellationTest:Callback','Callback closed the UI then failed');
        end
    end
end
