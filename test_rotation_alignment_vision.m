function tests = test_rotation_alignment_vision
    tests = functiontests(localfunctions);
end

function testRawPoseAndWrap(t)
    cfg = ConfigManager(struct());
    expected = {'red','green','empty','empty','empty','blue'};
    d = struct('color_name', {'red','green','blue'}, 'angle', {359.5,59.5,299.5});
    m = VisionSystem.estimate_alignment(d, expected, 0, cfg.rotation_alignment);
    verifyTrue(t,m.valid); verifyEqual(t,m.residual_deg,-.5,'AbsTol',1e-10);
    verifyEqual(t,m.matched_count,3);
    verifyEqual(t,m.max_abs_residual_deg,.5,'AbsTol',1e-10);
    d(2).angle = 64;
    verifyFalse(t,VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment).valid);
end

function testStrictCameraCannotFallback(t)
    [~,bc,~] = setup_board(120);
    bc.is_simulation = false; bc.cam = [];
    verifyError(t,@() bc.get_frame(true),'BoardController:CameraUnavailable');
    bc.cam = struct('snapshot',@() error('test:camera','Camera lost'));
    verifyError(t,@() bc.get_frame(true),'BoardController:CameraCaptureFailed');
    verifySize(t,bc.get_frame(),[480 640 3]);
end

function testRejectMissingExtraAmbiguousAndNonfinite(t)
    cfg = ConfigManager(struct());
    expected = {'red','green','empty','empty','empty','empty'};
    d = struct('color_name', {'red','green'}, 'angle', {0,60});
    verifyFalse(t,VisionSystem.estimate_alignment(d(2),expected,0,cfg.rotation_alignment).valid);
    extra = [d struct('color_name','blue','angle',120)];
    verifyFalse(t,VisionSystem.estimate_alignment(extra,expected,0,cfg.rotation_alignment).valid);
    duplicate = [d(1) d(1)];
    verifyFalse(t,VisionSystem.estimate_alignment(duplicate,expected,0,cfg.rotation_alignment).valid);
    d(1).angle = NaN;
    verifyFalse(t,VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment).valid);
    verifyFalse(t,VisionSystem.estimate_alignment(struct('color_name',{},'angle',{}),repmat({'empty'},1,6),0,cfg.rotation_alignment).valid);
end

function testSyntheticCoordinatesAndFractionalAccumulation(t)
    colors = {'red','green','blue','yellow','black','empty'};
    for ref = [0 120 17.25]
        [cfg,bc,vs] = setup_board(ref); %#ok<ASGLU>
        bc.set_board_colors(colors);
        [slots,~,~,~] = vs.read_board(bc.get_frame(),bc.background_frame,true);
        verifyEqual(t,slots,colors);
        bc.rotate_board(.75);
        m = vs.measure_alignment(bc.get_frame(),bc.background_frame,colors,0);
        verifyTrue(t,m.valid); verifyEqual(t,m.residual_deg,.75,'AbsTol',.25);
        bc.rotate_board(-.75);
        verifyEqual(t,bc.simulation_rotation_residual_deg,0,'AbsTol',1e-10);
        bc.rotate_board(20); bc.rotate_board(20); bc.rotate_board(20);
        verifyEqual(t,bc.world_slots,circshift(colors,1));
        verifyEqual(t,bc.simulation_rotation_residual_deg,0,'AbsTol',1e-10);
        bc.set_board_colors(colors);
        verifyEqual(t,bc.cumulative_rotation,0);
    end
end

function testSimulationCannotPickupMisaligned(t)
    [~,bc,~] = setup_board(120);
    bc.set_board_colors({'red','green','blue','yellow','black','empty'});
    bc.rotate_board(5); bc.move_arm('down'); bc.activate_magnet('on');
    verifyEqual(t,bc.held_washer,'empty');
    verifyEqual(t,bc.world_slots{1},'red');
    bc.move_arm('up'); bc.move_arm('down');
    verifyEqual(t,bc.held_washer,'empty');
end

function [cfg,bc,vs] = setup_board(ref)
    cfg = ConfigManager(struct('simulation',true,'board_geometry',struct('reference_axis_deg',ref), ...
        'simulation_timing',struct('rotate_board_ms',0,'move_arm_ms',0,'activate_magnet_ms',0)));
    gs = GameState(cfg); bc = BoardController(gs,cfg); vs = VisionSystem(gs,cfg);
end
