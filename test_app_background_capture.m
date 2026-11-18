function tests = test_app_background_capture
% Focused operator capture regressions; live acquisition is mocked after startup.
    tests = functiontests(localfunctions);
end

function setup(testCase)
    [fig, gs] = app('synthetic');
    testCase.TestData.fig = fig;
    testCase.TestData.gs = gs;
    testCase.TestData.bc = fig.UserData.boardController;
end

function teardown(testCase)
    fig = testCase.TestData.fig;
    if isvalid(fig), close(fig); end
end

function testSyntheticCapturePreservesBoard(testCase)
    fig = testCase.TestData.fig; bc = testCase.TestData.bc; gs = testCase.TestData.gs;
    fig.UserData.load_template_fn();
    slots = bc.world_slots; current = gs.current_configuration;
    desired = gs.desired_configuration; commands = bc.command_log;
    expected = bc.render_synthetic_board('background', {});
    bc.background_frame = zeros(size(expected), 'uint8');
    gs.images.image_background = bc.background_frame;
    pushCapture(fig);
    verifyEqual(testCase, bc.background_frame, expected);
    verifyEqual(testCase, gs.images.image_background, expected);
    verifyEqual(testCase, bc.world_slots, slots);
    verifyEqual(testCase, gs.current_configuration, current);
    verifyEqual(testCase, gs.desired_configuration, desired);
    verifyEqual(testCase, bc.command_log, commands);
    verifyTrue(testCase, contains(lower(fig.UserData.capture_status.Text), 'captured'));
end

function testHardwareCaptureAndRecapture(testCase)
    fig = testCase.TestData.fig; bc = testCase.TestData.bc; gs = testCase.TestData.gs;
    expected = uint8(ones(size(bc.background_frame)) * 123);
    bc.is_simulation = false; bc.cam = struct('snapshot', @() expected);
    pushCapture(fig);
    verifyEqual(testCase, bc.background_frame, expected);
    verifyEqual(testCase, gs.images.image_background, expected);
    expected = uint8(ones(size(expected)) * 175);
    bc.cam.snapshot = @() expected;
    pushCapture(fig);
    verifyEqual(testCase, bc.background_frame, expected);
    verifyEqual(testCase, gs.images.image_background, expected);
    verifyEmpty(testCase, bc.command_log);
end

function testInvalidCaptureIsAtomic(testCase)
    fig = testCase.TestData.fig; bc = testCase.TestData.bc; gs = testCase.TestData.gs;
    old = bc.background_frame;
    other = uint8(ones(size(old)) * 17);
    gs.images.image_background = other;
    bad = {[], zeros(12, 12, 3), zeros(size(old,1),size(old,2)), ...
        nan(size(old)), inf(size(old)), complex(ones(size(old)),ones(size(old))), 'invalid'};
    bc.is_simulation = false;
    for k = 1:numel(bad)
        frame = bad{k}; bc.cam = struct('snapshot', @() frame);
        pushCapture(fig);
        verifyEqual(testCase, bc.background_frame, old);
        verifyEqual(testCase, gs.images.image_background, other);
        verifyTrue(testCase, contains(lower(fig.UserData.capture_status.Text), 'failed'));
    end
    bc.cam = struct('snapshot', @failedSnapshot);
    pushCapture(fig);
    verifyEqual(testCase, bc.background_frame, old);
    verifyEqual(testCase, gs.images.image_background, other);
    verifyTrue(testCase, contains(fig.UserData.capture_status.Text, 'camera disconnected'));
    for camera = {[], struct('unsupported', true)}
        bc.cam = camera{1}; pushCapture(fig);
        verifyEqual(testCase, bc.background_frame, old);
        verifyEqual(testCase, gs.images.image_background, other);
        verifyTrue(testCase, contains(lower(fig.UserData.capture_status.Text), 'failed'));
    end
end

function testReadBoardUsesRecapturedReference(testCase)
    fig = testCase.TestData.fig; bc = testCase.TestData.bc;
    bc.set_board_colors({'red','empty','empty','empty','empty','empty'});
    frame = bc.get_frame();
    bc.is_simulation = false; bc.cam = struct('snapshot', @() frame);
    fig.UserData.read_board_fn();
    verifyEqual(testCase, sum(~strcmp(fig.UserData.table.Data(:,2), 'empty')), 1);
    pushCapture(fig);
    fig.UserData.read_board_fn();
    verifyTrue(testCase, all(strcmp(fig.UserData.table.Data(:,2), 'empty')));
end

function testSolveGuardAndRestoration(testCase)
    fig = testCase.TestData.fig; bc = testCase.TestData.bc;
    verifyTrue(testCase, isfield(fig.UserData, 'btn_capture'));
    fig.UserData.solve_board_fn(); % Not Read validation return.
    verifyEqual(testCase, char(fig.UserData.btn_capture.Enable), 'on');
    fig.UserData.load_template_fn();
    fig.UserData.configManager.simulation_timing = struct( ...
        'rotate_board_ms',0,'move_arm_ms',0,'activate_magnet_ms',0);
    % Synthetic rendering places 0 degrees on the horizontal image axis.
    fig.UserData.configManager.board_geometry.reference_axis_deg = 0;
    old = bc.background_frame;
    attempts = 0;
    fig.UserData.moveExecutor.frame_update_callback = @attemptCapture;
    fig.UserData.solve_board_fn();
    verifyGreaterThan(testCase, attempts, 0);
    verifyTrue(testCase, isfield(testCase.TestData.gs.solve_result, 'execution_report'));
    verifyEqual(testCase, bc.background_frame, old);
    verifyEqual(testCase, char(fig.UserData.btn_capture.Enable), 'on');
    verifyEqual(testCase, char(fig.UserData.btn_solve.Enable), 'on');
    verifyEqual(testCase, char(fig.UserData.btn_arm.Enable), 'on');
    fig.UserData.load_template_fn();
    % Strict initial pose capture fails before any hardware command can run.
    camera = bc.cam;
    commands = bc.command_log;
    bc.is_simulation = false;
    bc.cam = struct('snapshot', @failedSnapshot);
    failure_output = evalc('fig.UserData.solve_board_fn();');
    verifyTrue(testCase, contains(failure_output, 'Solver / Execution Error'));
    verifyTrue(testCase, contains(failure_output, 'camera disconnected'));
    diagnostics = strjoin(string(fig.UserData.solve_diagnostics.Value), newline);
    verifyTrue(testCase, contains(diagnostics, 'Solver / Execution Error'));
    verifyTrue(testCase, contains(diagnostics, 'Board reread failed'));
    verifyEqual(testCase, count(diagnostics, 'camera disconnected'), 2);
    verifyEqual(testCase, fig.UserData.table.Data(:, 2), repmat({'Not Read'}, 6, 1));
    verifyEqual(testCase, fig.UserData.table.Data(:, 3), {'blue'; 'green'; 'black'; 'red'; 'empty'; 'yellow'});
    verifyEqual(testCase, char(fig.UserData.btn_read.Enable), 'on');
    verifyEqual(testCase, bc.command_log, commands);
    verifyEqual(testCase, char(fig.UserData.btn_capture.Enable), 'on');
    verifyEqual(testCase, char(fig.UserData.btn_solve.Enable), 'on');
    bc.is_simulation = true;
    bc.cam = camera;
    pushCapture(fig);
    verifyTrue(testCase, contains(lower(fig.UserData.capture_status.Text), 'captured'));

    function attemptCapture(varargin)
        attempts = attempts + 1;
        verifyEqual(testCase, char(fig.UserData.btn_capture.Enable), 'off');
        arm = fig.UserData.btn_arm;
        verifyEqual(testCase, char(arm.Enable), 'off');
        command_count = numel(bc.command_log);
        arm.ButtonPushedFcn(arm, []);
        verifyNumElements(testCase, bc.command_log, command_count);
        fig.UserData.capture_background_fn(); % Direct invocation must also be guarded.
        verifyTrue(testCase, contains(lower(fig.UserData.capture_status.Text), 'solv'));
        verifyEqual(testCase, bc.background_frame, old);
    end
end

function testArmToggleTracksSuccessfulCommands(testCase)
    fig = testCase.TestData.fig; bc = testCase.TestData.bc;
    cfg = fig.UserData.configManager;
    cfg.simulation_timing.move_arm_ms = 0;
    button = fig.UserData.btn_arm;
    verifyEqual(testCase, char(button.Visible), 'on');
    verifyEqual(testCase, button.Text, 'Lower Arm');
    button.ButtonPushedFcn(button, []);
    verifyEqual(testCase, bc.arm_position, 'down');
    verifyEqual(testCase, button.Text, 'Raise Arm');
    fig.UserData.load_template_fn();
    commands = bc.command_log;
    output = evalc('fig.UserData.solve_board_fn();');
    verifyTrue(testCase, contains(output, 'Raise the arm before solving'));
    verifyEqual(testCase, bc.command_log, commands);
    button.ButtonPushedFcn(button, []);
    verifyEqual(testCase, bc.arm_position, 'up');
    verifyEqual(testCase, button.Text, 'Lower Arm');

    bc.is_simulation = false;
    bc.actuator = struct('assert_ready', @() error('ArmTest:Disconnected', 'test actuator unavailable'));
    output = evalc('button.ButtonPushedFcn(button, []);');
    verifyTrue(testCase, contains(output, 'test actuator unavailable'));
    verifyEqual(testCase, bc.arm_position, 'up');
    verifyEqual(testCase, button.Text, 'Lower Arm');
    verifyEqual(testCase, char(button.Enable), 'on');
end

function testArmToggleAndVectorCanBeHidden(testCase)
    cfg = ConfigManager('synthetic');
    cfg.app_ui.enable_arm_toggle = false;
    cfg.app_ui.enable_alignment_vector = false;
    fig = app(cfg);
    cleanupFigure = onCleanup(@() close(fig));
    button = fig.UserData.btn_arm;
    verifyEqual(testCase, char(button.Visible), 'off');
    button.ButtonPushedFcn(button, []);
    verifyEqual(testCase, fig.UserData.boardController.arm_position, 'up');
    fig.UserData.boardController.set_board_colors({'red','empty','empty','empty','empty','empty'});
    fig.UserData.read_board_fn();
    verifyEmpty(testCase, findobj(fig.UserData.ax_video, 'Tag', 'boardAlignmentVector'));
end

function testAlignmentVectorFollowsReferenceAndClearsOnCapture(testCase)
    fig = testCase.TestData.fig; bc = testCase.TestData.bc;
    u = fig.UserData;
    ref = findobj(u.ax_video, 'Tag', 'boardReference');
    center = [ref.XData(1), ref.YData(1)];
    u.start_reference_drag_fn();
    u.move_reference_drag_fn(center + [100, 0]);
    u.end_reference_drag_fn();
    bc.set_board_colors({'red','empty','empty','empty','empty','empty'});
    u.configManager.simulation_timing.rotate_board_ms = 0;
    bc.rotate_board(12);
    u.read_board_fn();
    arrow = findobj(u.ax_video, 'Tag', 'boardAlignmentVector');
    verifyNumElements(testCase, arrow, 1);
    verifyEqual(testCase, arrow.YData + arrow.VData, center(2), 'AbsTol', 1e-6);
    u.start_reference_drag_fn();
    u.move_reference_drag_fn(center + [100, 1]);
    u.end_reference_drag_fn();
    arrow = findobj(u.ax_video, 'Tag', 'boardAlignmentVector');
    verifyNumElements(testCase, arrow, 1);
    endpoint = [arrow.XData + arrow.UData, arrow.YData + arrow.VData];
    verifyEqual(testCase, endpoint(2)-center(2), (endpoint(1)-center(1))/100, 'AbsTol', 1e-6);
    pushCapture(fig);
    verifyEmpty(testCase, findobj(u.ax_video, 'Tag', 'boardAlignmentVector'));
end

function pushCapture(fig)
    button = fig.UserData.btn_capture;
    button.ButtonPushedFcn(button, []);
end

function frame = failedSnapshot
    frame = []; %#ok<NASGU> Exception-only camera mock still declares snapshot's output.
    error('CaptureTest:Disconnected', 'camera disconnected');
end
