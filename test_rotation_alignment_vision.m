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
    verifyTrue(t,VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment).valid);
    d(2).angle = 65;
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

function testSlotFailureReportsDetectedAngleAcrossWrap(t)
    [~,bc,vs] = setup_board(0);
    bc.set_board_colors({'red','empty','empty','empty','empty','empty'});
    bc.rotate_board(-1);
    try
        vs.verify_slot_at_zero(bc.get_frame(),bc.background_frame,'blue','Drop verification');
        assertFail(t,'Expected the mismatched slot to fail.');
    catch ME
        assertEqual(t,ME.identifier,'VisionSystem:VerificationFailed');
        verifySubstring(t,ME.message,'Drop verification');
        verifySubstring(t,ME.message,'expected "blue"');
        verifySubstring(t,ME.message,'detected "red"');
        verifyMatches(t,ME.message,'red detected angle 35[89]\.\d+ degrees');
        verifySubstring(t,ME.message,'reference angle 0.000 degrees');
        verifySubstring(t,ME.message,'signed difference -');
    end
end

function testEmptySlotFailureReportsUnavailableAngle(t)
    [~,bc,vs] = setup_board(0);
    bc.set_board_colors({'empty','red','empty','empty','empty','empty'});
    try
        vs.verify_slot_at_zero(bc.get_frame(),bc.background_frame,'blue','Drop verification');
        assertFail(t,'Expected the empty slot to fail.');
    catch ME
        assertEqual(t,ME.identifier,'VisionSystem:VerificationFailed');
        verifySubstring(t,ME.message,'detected "empty"');
        verifySubstring(t,ME.message,'detected angle unavailable');
        verifySubstring(t,ME.message,'reference angle 0.000 degrees');
        verifySubstring(t,ME.message,'signed difference unavailable');
    end
end

function testOvercountReportsObservedAnglesAndQualificationLimit(t)
    [cfg,bc,vs] = setup_board(0);
    cfg.washer_qualification.max_washers = 1;
    bc.set_board_colors({'red','blue','empty','empty','empty','empty'});
    bc.rotate_board(-1);
    try
        vs.read_board(bc.get_frame(),bc.background_frame,true);
        assertFail(t,'Expected the qualified count to exceed the maximum.');
    catch ME
        assertEqual(t,ME.identifier,'VisionSystem:TooManyWashers');
        verifySubstring(t,ME.message,'maximum allowed is 1');
        verifySubstring(t,ME.message,'2 qualified detections');
        verifySubstring(t,ME.message,'Observed snapped slots: red at 0.000 degrees, blue at 60.000 degrees');
        verifyMatches(t,ME.message,'red detected angle 35[89]\.\d+ degrees');
        verifySubstring(t,ME.message,'snapped slot reference angle 0.000 degrees');
        verifySubstring(t,ME.message,'signed difference -');
    end
end

function testBoardReadWithoutValidImagesReportsUnavailableAngles(t)
    [~,bc,vs] = setup_board(0);
    frame = bc.get_frame();
    invalid_background = bc.background_frame(1:8,1:8,:);
    try
        vs.read_board(frame,invalid_background,true);
        assertFail(t,'Expected incompatible image dimensions to fail.');
    catch ME
        verifyEqual(t,ME.identifier,'');
        verifySubstring(t,ME.message,'Board read failed');
        verifySubstring(t,ME.message,'Detected angle unavailable');
        verifySubstring(t,ME.message,'expected angle unavailable');
        verifySubstring(t,ME.message,'signed difference unavailable');
        verifySubstring(t,ME.message,'Image must match background image dimensions');
    end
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

function testInitialAcquisitionMatchesRepeatedColorsAndShuffledDetections(t)
    cfg = ConfigManager(struct());
    expected = {'red','red','empty','green','empty','blue'};
    for offset = [-25 25]
        d = struct('color_name',{'blue','red','green','red'}, ...
            'angle',num2cell(mod([300 60 180 0]+offset,360)));
        m = VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment,true);
        verifyTrue(t,m.valid,m.reason);
        verifyEqual(t,m.residual_deg,offset,'AbsTol',1e-10);
        verifyEqual(t,m.max_abs_residual_deg,abs(offset),'AbsTol',1e-10);
        verifyEqual(t,m.matched_count,4);
        verifyEqual(t,m.valid_washers,d);
        tracking = VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment,false);
        verifyFalse(t,tracking.valid);
        default_tracking = VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment);
        verifyFalse(t,default_tracking.valid);
    end
end

function testAcquisitionExclusiveHalfSlotAndTrackingInclusiveConfiguredLimit(t)
    cfg = ConfigManager(struct());
    expected = {'red','empty','empty','empty','empty','empty'};
    for offset = [-30 30 -30.01 30.01]
        d = struct('color_name','red','angle',mod(offset,360));
        m = VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment,true);
        verifyFalse(t,m.valid);
        verifyNotEmpty(t,regexpi(m.reason,'recalibrat|READ BOARD','once'));
    end
    for offset = [-29.99 29.99]
        d = struct('color_name','red','angle',mod(offset,360));
        m = VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment,true);
        verifyTrue(t,m.valid,m.reason);
    end
    for offset = [-cfg.rotation_alignment.association_limit_deg cfg.rotation_alignment.association_limit_deg]
        d = struct('color_name','red','angle',mod(offset,360));
        m = VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment,false);
        verifyTrue(t,m.valid,m.reason);
    end
end

function testAcquisitionPreservesSafetyRejections(t)
    cfg = ConfigManager(struct());
    expected = {'red','green','empty','empty','empty','empty'};
    d = struct('color_name',{'red','green'},'angle',{25,85});
    cases = {d(1), [d struct('color_name','blue','angle',145)], [d(1) d(1)]};
    for k = 1:numel(cases)
        m = VisionSystem.estimate_alignment(cases{k},expected,0,cfg.rotation_alignment,true);
        verifyFalse(t,m.valid);
    end
    malformed = {NaN, Inf, [], [25 26], 25+1i, '25'};
    for k = 1:numel(malformed)
        invalid = d; invalid(1).angle = malformed{k};
        m = VisionSystem.estimate_alignment(invalid,expected,0,cfg.rotation_alignment,true);
        verifyFalse(t,m.valid);
    end
    m = VisionSystem.estimate_alignment(rmfield(d,'angle'),expected,0,cfg.rotation_alignment,true);
    verifyFalse(t,m.valid);
    m = VisionSystem.estimate_alignment(rmfield(d,'color_name'),expected,0,cfg.rotation_alignment,true);
    verifyFalse(t,m.valid);
    m = VisionSystem.estimate_alignment(d,expected(1:5),0,cfg.rotation_alignment,true);
    verifyFalse(t,m.valid);
    m = VisionSystem.estimate_alignment(d,expected,NaN,cfg.rotation_alignment,true);
    verifyFalse(t,m.valid);
    m = VisionSystem.estimate_alignment(struct('color_name',{},'angle',{}), ...
        repmat({'empty'},1,6),0,cfg.rotation_alignment,true);
    verifyFalse(t,m.valid);
    d(2).angle = 60+25-3*cfg.rotation_alignment.tolerance_deg;
    m = VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment,true);
    verifyFalse(t,m.valid);
    verifyNotEmpty(t,strfind(m.reason,'disagree'));
end

function testAcquisitionWrapAndResidualDisagreementTolerance(t)
    cfg = ConfigManager(struct());
    expected = {'red','green','empty','empty','empty','blue'};
    for nominal = [0 360]
        for offset = [-25 25]
            d = struct('color_name',{'red','green','blue'}, ...
                'angle',num2cell(mod([0 60 300]+nominal+offset,360)));
            m = VisionSystem.estimate_alignment(d,expected,nominal,cfg.rotation_alignment,true);
            verifyTrue(t,m.valid,m.reason);
            verifyEqual(t,m.residual_deg,offset,'AbsTol',1e-10);
        end
    end
    % Opposite deviations exactly at the configured tolerance remain valid.
    expected = {'red','green','empty','empty','empty','empty'};
    tolerance = cfg.rotation_alignment.tolerance_deg;
    d = struct('color_name',{'red','green'},'angle',{25-tolerance,85+tolerance});
    m = VisionSystem.estimate_alignment(d,expected,0,cfg.rotation_alignment,true);
    verifyTrue(t,m.valid,m.reason);
    verifyEqual(t,m.residual_deg,25,'AbsTol',1e-10);
end

function testReadBoardAtTwentyFiveDegreesSupportsInitialAcquisition(t)
    colors = {'red','red','empty','green','empty','blue'};
    for ref = [0 360]
        for offset = [-25 25]
            [~,bc,vs] = setup_board(ref);
            bc.set_board_colors(colors);
            bc.rotate_board(offset);
            frame = bc.get_frame();
            [snapped,~,~,~] = vs.read_board(frame,bc.background_frame,true);
            verifyEqual(t,snapped,colors);
            acquired = vs.measure_alignment(frame,bc.background_frame,snapped,0,true);
            verifyTrue(t,acquired.valid,acquired.reason);
            verifyEqual(t,acquired.residual_deg,offset,'AbsTol',.25);
            tracking = vs.measure_alignment(frame,bc.background_frame,snapped,0,false);
            verifyFalse(t,tracking.valid);
            default_tracking = vs.measure_alignment(frame,bc.background_frame,snapped,0);
            verifyFalse(t,default_tracking.valid);
        end
    end
end

function testSharedOffsetRecoveryUsesTheFullColorLayout(t)
    cfg = ConfigManager(struct());
    expected = {'red','red','empty','blue','empty','empty'};
    for offset = [-25,25]
        d = struct('color_name',{'blue','red','red'}, ...
            'angle',num2cell(mod([180,0,60]+359+offset,360)));
        m = VisionSystem.estimate_alignment(d,expected,359,cfg.rotation_alignment,false,true);
        verifyTrue(t,m.valid,m.reason);
        verifyTrue(t,m.recovered);
        verifyEqual(t,m.residual_deg,offset,'AbsTol',1e-10);
        verifyEqual(t,m.mean_abs_residual_deg,25,'AbsTol',1e-10);
        verifyEqual(t,m.matched_angles_deg,[539,359,419]);
    end
end

function testSharedOffsetRecoveryRejectsInvalidAndAmbiguousLayouts(t)
    cfg = ConfigManager(struct());
    settings = cfg.rotation_alignment;
    expected = {'red','red','empty','blue','empty','empty'};
    d = struct('color_name',{'red','red','blue'},'angle',{25,85,205});
    extra = [d struct('color_name','blue','angle',265)];
    wrong_color = d; wrong_color(3).color_name = 'green';
    displaced = d; displaced(3).angle = 215;
    nonfinite = d; nonfinite(1).angle = NaN;
    for invalid = {d(1:2),extra,wrong_color,displaced,nonfinite}
        m = VisionSystem.estimate_alignment(invalid{1},expected,0,settings,false,true);
        verifyFalse(t,m.valid);
    end
    for offset = [-31,-30,30,31]
        shifted = struct('color_name',{'red','red','blue'}, ...
            'angle',num2cell(mod([0,60,180]+offset,360)));
        m = VisionSystem.estimate_alignment(shifted,expected,0,settings,false,true);
        verifyFalse(t,m.valid);
        verifySubstring(t,m.reason,'less than 30 degrees');
    end
    symmetric = {'red','empty','empty','red','empty','empty'};
    d = struct('color_name',{'red','red'},'angle',{25,205});
    m = VisionSystem.estimate_alignment(d,symmetric,0,settings,false,true);
    verifyFalse(t,m.valid);
    verifySubstring(t,m.reason,'Multiple board orientations');
end
