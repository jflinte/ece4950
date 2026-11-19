function tests = test_board_rotation_alignment
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    helper_path = fullfile(fileparts(mfilename('fullpath')),'tests','helpers');
    addpath(helper_path); t.TestData.helper_path = helper_path;
end

function teardownOnce(t)
    rmpath(t.TestData.helper_path);
end

function [ex,rig,cfg] = fixture()
    cfg = ConfigManager(struct());
    rig = AlignmentTestRig();
    ex = MoveExecutor(rig,rig,[],cfg);
end

function testFractionalShortestRotation(t)
    verifyEqual(t,MoveExecutor.shortest_rotation(359.25),-.75,'AbsTol',1e-12);
end

function testInitialAcquisitionCorrectsBothSignsWithoutLearning(t)
    for offset = [-25,25]
        [ex,rig,cfg] = fixture();
        rig.offset_deg = offset;
        cfg.rotation_alignment.positive_bias_deg = .75;
        cfg.rotation_alignment.negative_bias_deg = -.5;
        original = cfg.rotation_alignment;
        res = struct('steps',[],'reference_washer','red');
        report = ex.execute_solution(res,rig.colors,rig.colors);
        verifyEqual(t,rig.rotations,-sign(offset)*[10,10,5],'AbsTol',1e-9);
        verifyEqual(t,report.alignment_corrections,3);
        verifyEqual(t,report.final_slot_colors,rig.colors);
        verifyEqual(t,report.net_rotation_deg,0);
        verifyEqual(t,cfg.rotation_alignment,original);
        verifyEqual(t,nnz(rig.acquisition_modes),1);
        verifyEqual(t,rig.acquisition_modes(1),1);
        verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
    end
end

function testInitialAcquisitionCompletesBeforeTransfer(t)
    for offset = [-25,25]
        [ex,rig,cfg] = fixture(); rig.offset_deg = offset;
        initial = rig.colors;
        desired = initial; desired([1,2]) = desired([2,1]);
        cb = struct('current_pos',2,'target_pos',1,'washer','red');
        res = struct('steps',struct('cost_breakdown',cb),'reference_washer','red');
        report = ex.execute_solution(res,initial,desired);
        verifyEqual(t,rig.rotations(1:3),-sign(offset)*[10,10,5],'AbsTol',1e-9);
        verifyEqual(t,report.final_slot_colors,desired);
        verifyEqual(t,report.verifications_passed,2);
        first_down = find(strcmp(rig.event_log,'arm:down'),1);
        verifyEqual(t,nnz(strcmp(rig.event_log(1:first_down),'rotate')),4);
        verifyEqual(t,nnz(rig.acquisition_modes),1);
        verifyEqual(t,cfg.rotation_alignment.positive_bias_deg,0,'AbsTol',1e-9);
        verifyEqual(t,cfg.rotation_alignment.negative_bias_deg,0,'AbsTol',1e-9);
    end
end

function testInitialAcquisitionRejectsBoundaryAndMissingLandmarks(t)
    for offset = [-30,30]
        [ex,rig,~] = fixture(); rig.offset_deg = offset;
        res = struct('steps',[],'reference_washer','red');
        verifyError(t,@() ex.execute_solution(res,rig.colors,rig.colors), ...
            'MoveExecutor:AlignmentUnobservable');
        verifyEmpty(t,rig.rotations);
        verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
    end
    [ex,rig,~] = fixture(); initial = rig.colors; rig.colors{2} = 'empty';
    verifyError(t,@() ex.execute_solution(res,initial,initial), ...
        'MoveExecutor:AlignmentUnobservable');
    verifyEmpty(t,rig.rotations);
end

function testAcquisitionCannotBeReusedAfterFailedCorrection(t)
    [ex,rig,~] = fixture(); rig.offset_deg = 25; rig.stuck = true;
    res = struct('steps',[],'reference_washer','red');
    verifyError(t,@() ex.execute_solution(res,rig.colors,rig.colors), ...
        'MoveExecutor:AlignmentUnobservable');
    verifyEqual(t,rig.rotations,-10,'AbsTol',1e-9);
    verifyEqual(t,rig.acquisition_modes,[1,0]);
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
end

function testInitialCorrectionCaptureFailureStopsBeforeTransfer(t)
    [ex,rig,cfg] = fixture(); rig.offset_deg = 25;
    rig.fail_capture_number = 2; original = cfg.rotation_alignment;
    cb = struct('current_pos',2,'target_pos',1,'washer','red');
    res = struct('steps',struct('cost_breakdown',cb),'reference_washer','red');
    verifyError(t,@() ex.execute_solution(res,rig.colors,rig.colors),'AlignmentTest:Camera');
    verifyEqual(t,rig.rotations,-10,'AbsTol',1e-9);
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
    verifyEqual(t,cfg.rotation_alignment,original);
end

function testNominalMoveRecoversBothSignsBeforeDescent(t)
    [ex,rig,~] = fixture();
    rig.negative_error_deg = -25; rig.positive_error_deg = 25;
    initial = rig.colors; desired = initial; desired([1,2]) = desired([2,1]);
    cb = struct('current_pos',2,'target_pos',1,'washer','red');
    res = struct('steps',struct('cost_breakdown',cb),'reference_washer','red');
    report = ex.execute_solution(res,initial,desired);
    verifyEqual(t,report.final_slot_colors,desired);
    verifyEqual(t,rig.rotations,[-60,10,10,5,60,-10,-10,-5],'AbsTol',1e-9);
    verifyEqual(t,nnz(rig.acquisition_modes),1);
    downs = find(strcmp(rig.event_log,'arm:down'));
    turns = find(strcmp(rig.event_log,'rotate'));
    verifyEqual(t,arrayfun(@(down) nnz(turns < down),downs),[4,8]);
    for turn = turns
        verifyEqual(t,rig.event_log(turn+(1:2)),{'capture','measure:valid'});
    end
end

function testSharedOffsetRecoveryStopsWhenCorrectionDoesNotImprove(t)
    [ex,rig,cfg] = fixture();
    rig.negative_error_deg = -25; rig.correction_gain = 0;
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors), ...
        'MoveExecutor:AlignmentFailed');
    verifyEqual(t,rig.rotations,[-60,10]);
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
    verifyEqual(t,cfg.rotation_alignment.negative_bias_deg,0);
end

function testRealSyntheticSolveCorrectsInitialTwentyFiveDegreeOffset(t)
    template = fullfile('configs','washer_algorithm','config_template.json');
    data = jsondecode(fileread(template));
    initial = reshape(struct2cell(data.initial_position),1,[]);
    desired = reshape(struct2cell(data.final_position),1,[]);
    solution = washer_algorithm(template,'LOW');
    for offset = [-25,25]
        cfg = ConfigManager(struct('simulation',true, ...
            'board_geometry',struct('reference_axis_deg',359.9), ...
            'simulation_timing',struct('rotate_board_ms',0,'move_arm_ms',0,'activate_magnet_ms',0)));
        gs = GameState(cfg); bc = BoardController(gs,cfg); vs = VisionSystem(gs,cfg);
        bc.set_board_colors(initial); bc.rotate_board(offset);
        snapped = vs.read_board(bc.get_frame(),bc.background_frame,true);
        verifyEqual(t,snapped,initial);
        ex = MoveExecutor(bc,vs,gs,cfg);
        report = ex.execute_solution(solution,snapped,desired);
        verifyEqual(t,report.final_slot_colors,desired);
        verifyGreaterThanOrEqual(t,report.alignment_corrections,3);
        verifyEqual(t,report.verifications_passed,2*report.transfers_executed);
        measured = vs.measure_alignment(bc.get_frame(),bc.background_frame,desired,0);
        verifyTrue(t,measured.valid,measured.reason);
        verifyLessThanOrEqual(t,measured.max_abs_residual_deg,cfg.rotation_alignment.tolerance_deg);
    end
end

function testCorrectsBothDirectionsBeforeDescent(t)
    [ex,rig,cfg] = fixture();
    rig.positive_error_deg = 4; rig.negative_error_deg = -4;
    before = rig.colors;
    theta = ex.perform_single_transfer(2,1,'red',0,[],before);
    verifyEqual(t,theta,0,'AbsTol',1e-9);
    verifyEqual(t,rig.colors{1},'red');
    verifyEqual(t,rig.rotations,[-60,4,60,-4],'AbsTol',1e-9);
    downs = find(strcmp(rig.event_log,'arm:down'));
    verifyEqual(t,numel(downs),2);
    for idx = downs, verifyEqual(t,rig.event_log{idx-1},'measure:valid'); end
    verifyEqual(t,cfg.rotation_alignment.positive_bias_deg,-.8,'AbsTol',1e-9);
    verifyEqual(t,cfg.rotation_alignment.negative_bias_deg,.8,'AbsTol',1e-9);
end

function testZeroNominalMoveStillMeasures(t)
    [ex,rig,~] = fixture();
    rig.colors = {'red','empty','blue','green','yellow','black'};
    rig.offset_deg = 1.25;
    ex.perform_single_transfer(1,2,'red',0,[],rig.colors);
    first_down = find(strcmp(rig.event_log,'arm:down'),1);
    verifyEqual(t,rig.event_log{first_down-1},'measure:valid');
    verifyFalse(t,any(strcmp(rig.event_log(1:first_down),'rotate')));
end

function testRetryExhaustionNeverLowers(t)
    [ex,rig,~] = fixture();
    rig.colors = {'red','empty','blue','green','yellow','black'};
    rig.offset_deg = 7; rig.stuck = true;
    verifyError(t,@() ex.perform_single_transfer(1,2,'red',0,[],rig.colors), ...
        'MoveExecutor:AlignmentFailed');
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
    verifyEqual(t,numel(rig.rotations),3);
end

function testExhaustedAlignmentReportsMeasuredAndExpectedAngles(t)
    [ex,rig,~] = fixture();
    rig.offset_deg = -7;
    rig.stuck = true;
    initial = rig.colors;
    try
        ex.execute_solution(struct('steps',[]),initial,initial);
        assertFail(t,'Expected initial alignment to exhaust corrections.');
    catch ME
        assertEqual(t,ME.identifier,'MoveExecutor:AlignmentFailed');
        verifySubstring(t,ME.message,'Initial alignment');
        verifySubstring(t,ME.message,'after 3 corrections');
        verifySubstring(t,ME.message,'tolerance');
        verifySubstring(t,ME.message,'red detected angle 53.000 degrees');
        verifySubstring(t,ME.message,'expected angle 60.000 degrees');
        verifySubstring(t,ME.message,'signed difference -7.000 degrees');
    end
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
end

function testMissingLandmarkReportsUnmatchedDetections(t)
    [ex,rig,~] = fixture();
    initial = rig.colors;
    rig.colors{2} = 'empty';
    try
        ex.execute_solution(struct('steps',[]),initial,initial);
        assertFail(t,'Expected initial alignment to fail with a missing landmark.');
    catch ME
        assertEqual(t,ME.identifier,'MoveExecutor:AlignmentUnobservable');
        verifySubstring(t,ME.message,'Initial alignment');
        verifySubstring(t,ME.message,'4 qualified detections');
        verifySubstring(t,ME.message,'blue detected angle 120.000 degrees');
        verifySubstring(t,ME.message,'expected angle unavailable');
        verifySubstring(t,ME.message,'signed difference unavailable');
        verifySubstring(t,ME.message,'red at 60.000 degrees');
    end
    verifyEmpty(t,rig.rotations);
end

function testDropFailureRetainsMagnetAndDiscardsLearning(t)
    [ex,rig,cfg] = fixture(); rig.negative_error_deg = -4;
    rig.invalid_when_held = true;
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors), ...
        'MoveExecutor:AlignmentUnobservable');
    verifyEqual(t,nnz(strcmp(rig.event_log,'arm:down')),1);
    verifyTrue(t,rig.is_magnet_on); verifyEqual(t,rig.held_washer,'red');
    verifyEqual(t,cfg.rotation_alignment.negative_bias_deg,0);
end

function testMissingSourceNeverLowers(t)
    [ex,rig,~] = fixture(); expected = rig.colors;
    rig.colors{2} = 'empty';
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],expected), ...
        'MoveExecutor:AlignmentUnobservable');
    verifyEmpty(t,rig.rotations); verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
end

function testCameraAndMotorFailuresNeverLower(t)
    [ex,rig,~] = fixture(); rig.fail_capture = true;
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors),'AlignmentTest:Camera');
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
    rig.fail_capture = false; rig.fail_rotation = true;
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors),'AlignmentTest:Motor');
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
end

function testRetriesConfirmedPickupAndTransfersOnce(t)
    [ex,rig,~] = fixture();
    rig.missed_pickups = 2;
    ex.perform_single_transfer(2,1,'red',0,[],rig.colors);
    verifyEqual(t,rig.colors(1:2),{'red','empty'});
    verifyEqual(t,nnz(strcmp(rig.event_log,'magnet:on')),3);
    verifyEqual(t,rig.rotations,[-60 60]);
    starts = find(strcmp(rig.event_log,'magnet:on'));
    for k = starts(2:end)
        verifyEqual(t,rig.event_log(k-4:k-1),{'capture','measure:valid','magnet:off','arm:down'});
    end
end

function testPickupRetryExhaustionAndOverride(t)
    for limit = [2 0]
        [ex,rig,cfg] = fixture();
        cfg.execution_retries.pickup_retries = limit;
        rig.missed_pickups = Inf;
        try
            ex.perform_single_transfer(2,1,'red',0,[],rig.colors);
            assertFail(t,'Expected pickup retries to be exhausted.');
        catch ME
            assertEqual(t,ME.identifier,'MoveExecutor:PickupFailed');
            verifySubstring(t,ME.message,sprintf('%d pickup retries',limit));
            verifySubstring(t,ME.message,'red');
        end
        verifyEqual(t,nnz(strcmp(rig.event_log,'magnet:on')),limit+1);
        verifyEqual(t,rig.rotations,-60);
        verifyEqual(t,rig.colors(1:2),{'empty','red'});
        verifyEqual(t,rig.arm_position,'up');
    end
end

function testMissingAlignmentAndFinalLayoutRecover(t)
    [ex,rig,~] = fixture(); initial = rig.colors;
    rig.omitted_slot_by_capture = [2 0 0 2];
    report = ex.execute_solution(struct('steps',[]),initial,initial);
    verifyEqual(t,report.final_slot_colors,initial);
    verifyEqual(t,rig.captures,5);
    verifyEmpty(t,rig.rotations);
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
end

function testMissingDropUsesFreshFramesWithoutRepeatedMovement(t)
    [ex,rig,cfg] = fixture();
    cfg.execution_retries.pickup_retries = 0;
    rig.omitted_slot_by_capture = [zeros(1,5) 1 1 1];
    ex.perform_single_transfer(2,1,'red',0,[],rig.colors);
    verifyEqual(t,rig.captures,9);
    verifyEqual(t,nnz(strcmp(rig.event_log,'arm:down')),2);
    verifyEqual(t,nnz(strcmp(rig.event_log,'magnet:off')),1);
    verifyEqual(t,rig.rotations,[-60 60]);
end

function testMissingDropRecheckExhaustion(t)
    for limit = [0 1 3]
        [ex,rig,cfg] = fixture();
        cfg.execution_retries.vision_rechecks = limit;
        rig.omitted_slot_by_capture = [zeros(1,5) ones(1,limit+1)];
        try
            ex.perform_single_transfer(2,1,'red',0,[],rig.colors);
            assertFail(t,'Expected vision rechecks to be exhausted.');
        catch ME
            assertEqual(t,ME.identifier,'VisionSystem:VerificationFailed');
            verifySubstring(t,ME.message,sprintf('%d vision rechecks',limit));
            verifySubstring(t,ME.message,'remained undetected');
        end
        verifyEqual(t,rig.captures,6+limit);
        verifyEqual(t,nnz(strcmp(rig.event_log,'arm:down')),2);
    end
end

function testMissedLandmarkDoesNotConsumePickupRetry(t)
    [ex,rig,cfg] = fixture();
    cfg.execution_retries.pickup_retries = 1;
    rig.missed_pickups = 1;
    rig.omitted_slot_by_capture = [0 0 3];
    ex.perform_single_transfer(2,1,'red',0,[],rig.colors);
    postchecks = find(strcmp(rig.event_log,'postcheck'));
    verifyEqual(t,rig.event_log(postchecks(1):postchecks(2)),{'postcheck','capture','postcheck'});
    verifyEqual(t,nnz(strcmp(rig.event_log,'magnet:on')),2);
    verifyEqual(t,rig.colors(1:2),{'red','empty'});
end

function testUnexpectedPickupColorAndCameraFailureDoNotRetry(t)
    [ex,rig,~] = fixture();
    rig.reference_override_by_capture = {[],[],'blue'};
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors), ...
        'VisionSystem:VerificationFailed');
    verifyEqual(t,rig.captures,3);
    verifyEqual(t,nnz(strcmp(rig.event_log,'magnet:on')),1);

    [ex,rig,~] = fixture();
    rig.omitted_slot_by_capture = [0 0 3];
    rig.fail_capture_number = 4;
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors), ...
        'AlignmentTest:Camera');
    verifyEqual(t,nnz(strcmp(rig.event_log,'arm:down')),1);
    verifyEqual(t,rig.rotations,-60);
end

function testFailedPostconditionDiscardsLearning(t)
    [ex,rig,cfg] = fixture(); rig.positive_error_deg = 4;
    rig.fail_drop_verification = true;
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors), ...
        'VisionSystem:VerificationFailed');
    verifyEqual(t,cfg.rotation_alignment.positive_bias_deg,0);
end

function testInitialAndCameraOffsetNotLearnedAsMotorError(t)
    [ex,rig,cfg] = fixture();
    rig.offset_deg = 1; rig.camera_offset_deg = .25;
    ex.perform_single_transfer(2,1,'red',0,[],rig.colors);
    verifyEqual(t,cfg.rotation_alignment.positive_bias_deg,0,'AbsTol',1e-9);
    verifyEqual(t,cfg.rotation_alignment.negative_bias_deg,0,'AbsTol',1e-9);
end

function testRepeatedDirectionalBiasNeedsFewerCorrections(t)
    [ex,rig,cfg] = fixture(); cfg.rotation_alignment.learning_rate = .5;
    rig.positive_error_deg = 4; rig.negative_error_deg = -4;
    for run = 1:6
        rig.colors = {'empty','red','blue','green','yellow','black'};
        rig.offset_deg = 0; rig.rotations = [];
        ex.perform_single_transfer(2,1,'red',0,[],rig.colors);
        corrections(run) = nnz(abs(rig.rotations)<=10); %#ok<AGROW>
    end
    verifyLessThan(t,corrections(end),corrections(1));
end

function testFinalPoseCheckedAndDesiredColorsAsserted(t)
    [ex,rig,~] = fixture();
    res = struct('steps',[],'reference_washer','red');
    rig.offset_deg = 5;
    report = ex.execute_solution(res,rig.colors,rig.colors);
    verifyEqual(t,report.final_slot_colors,rig.colors);
    verifyEqual(t,report.alignment_corrections,1);
    verifyEqual(t,report.verifications_passed,0);
    bad = rig.colors; bad([2 3]) = bad([3 2]);
    verifyError(t,@() ex.execute_solution(res,rig.colors,bad),'MoveExecutor:FinalStateMismatch');
end

function testFinalLayoutReportsUniqueDesiredMatchesAndUnmatchedDuplicates(t)
    cfg = ConfigManager(struct('simulation',true, ...
        'simulation_timing',struct('rotate_board_ms',0,'move_arm_ms',0,'activate_magnet_ms',0)));
    gs = GameState(cfg);
    bc = BoardController(gs,cfg);
    vs = VisionSystem(gs,cfg);
    ex = MoveExecutor(bc,vs,gs,cfg);
    expected = {'red','red','empty','blue','empty','green'};
    bc.set_board_colors(expected);
    capture_number = 0;
    ex.frame_update_callback = @change_before_final_read;

    try
        ex.execute_solution(struct('steps',[]),expected,expected);
        assertFail(t,'Expected a final layout mismatch.');
    catch ME
        assertEqual(t,ME.identifier,'MoveExecutor:FinalStateMismatch');
        verifySubstring(t,ME.message,'Final layout verification');
        verifySubstring(t,ME.message,'Observed snapped slots: red at 0.000 degrees, blue at 60.000 degrees');
        verifyMatches(t,ME.message,'blue detected angle \d+\.\d+ degrees, expected angle 180\.000 degrees, signed difference -');
        verifyMatches(t,ME.message,'red detected angle \d+\.\d+ degrees, expected angle unavailable, signed difference unavailable');
        verifySubstring(t,ME.message,'snapped slot reference angle 60.000 degrees');
    end

    function change_before_final_read(~,~)
        capture_number = capture_number + 1;
        if capture_number == 2
            observed = expected;
            observed([2 4]) = observed([4 2]);
            bc.set_board_colors(observed);
        end
    end
end

function testRealSyntheticSolveFromTemplate(t)
    cfg = ConfigManager(struct('simulation',true,'board_geometry',struct('reference_axis_deg',120), ...
        'simulation_timing',struct('rotate_board_ms',0,'move_arm_ms',0,'activate_magnet_ms',0)));
    gs = GameState(cfg); bc = BoardController(gs,cfg); vs = VisionSystem(gs,cfg);
    template = fullfile('configs','washer_algorithm','config_template.json');
    data = jsondecode(fileread(template));
    initial = reshape(struct2cell(data.initial_position),1,[]);
    desired = reshape(struct2cell(data.final_position),1,[]);
    bc.set_board_colors(initial);
    solution = washer_algorithm(template,'LOW');
    ex = MoveExecutor(bc,vs,gs,cfg);
    report = ex.execute_solution(solution,initial,desired);
    verifyEqual(t,report.final_slot_colors,desired);
    verifyGreaterThan(t,report.transfers_executed,0);
    verifyEqual(t,report.verifications_passed,2*report.transfers_executed);
    verifyGreaterThanOrEqual(t,report.alignment_checks,2*report.transfers_executed+1);
end

function testAverageLandmarkErrorUsesConfiguredTolerance(t)
    [ex,rig,cfg] = fixture();
    rig.colors = {'red','empty','blue','green','empty','empty'};
    rig.landmark_deviation_deg = [2.7,0,0,0,0,0];
    cfg.rotation_alignment.max_corrections = 0;
    cfg.rotation_alignment.tolerance_deg = 0.8;
    verifyError(t,@() ex.perform_single_transfer(1,2,'red',0,[],rig.colors), ...
        'MoveExecutor:AlignmentFailed');
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
    cfg.rotation_alignment.tolerance_deg = 1;
    ex.perform_single_transfer(1,2,'red',0,[],rig.colors);
    first_down = find(strcmp(rig.event_log,'arm:down'),1);
    verifyNotEmpty(t,first_down);
    verifyFalse(t,any(strcmp(rig.event_log(1:first_down),'rotate')));
end

function testOppositeLandmarkErrorsCannotCancelTheDescentCheck(t)
    [ex,rig,cfg] = fixture();
    rig.colors = {'red','empty','blue','empty','empty','empty'};
    rig.landmark_deviation_deg = [-2,0,2,0,0,0];
    cfg.rotation_alignment.tolerance_deg = 1;
    verifyError(t,@() ex.perform_single_transfer(1,2,'red',0,[],rig.colors), ...
        'MoveExecutor:AlignmentFailed');
    verifyEmpty(t,rig.rotations);
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
end

function testAmbiguousDropRecoveryRetainsRaisedArmAndHeldWasher(t)
    [ex,rig,cfg] = fixture();
    rig.colors = {'empty','red','blue','empty','empty','blue'};
    rig.positive_error_deg = 25;
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors), ...
        'MoveExecutor:AlignmentUnobservable');
    verifyEqual(t,rig.rotations,[-60,60]);
    verifyEqual(t,nnz(strcmp(rig.event_log,'arm:down')),1);
    verifyEqual(t,rig.arm_position,'up');
    verifyTrue(t,rig.is_magnet_on);
    verifyEqual(t,rig.held_washer,'red');
    verifyEqual(t,cfg.rotation_alignment.positive_bias_deg,0);
end

function testCorrectionIsClippedAndReverified(t)
    [ex,rig,~] = fixture();
    rig.colors = {'red','empty','blue','green','yellow','black'};
    rig.offset_deg = 17;
    ex.perform_single_transfer(1,2,'red',0,[],rig.colors);
    verifyEqual(t,rig.rotations(1:2),[-10,-7],'AbsTol',1e-9);
    first_down = find(strcmp(rig.event_log,'arm:down'),1);
    verifyEqual(t,nnz(strcmp(rig.event_log(1:first_down),'measure:valid')),3);
end

function testCorrectionFailureDiscardsStagedLearning(t)
    [ex,rig,cfg] = fixture(); rig.negative_error_deg = -4;
    rig.fail_rotation_number = 2;
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors),'AlignmentTest:Motor');
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
    verifyEqual(t,cfg.rotation_alignment.negative_bias_deg,0);
    rig.fail_rotation_number = Inf; rig.offset_deg = 0;
    rig.rotations = []; rig.captures = 0; rig.fail_capture_number = 3;
    verifyError(t,@() ex.perform_single_transfer(2,1,'red',0,[],rig.colors),'AlignmentTest:Camera');
    verifyFalse(t,any(strcmp(rig.event_log,'arm:down')));
    verifyEqual(t,cfg.rotation_alignment.negative_bias_deg,0);
end

function testSyntheticOverrideCannotLearnOrPersistHardwareCalibration(t)
    path = [tempname,'.json'];
    data = struct('simulation',false, ...
        'rotation_alignment',struct('positive_bias_deg',1,'negative_bias_deg',-1), ...
        'simulation_timing',struct('rotate_board_ms',0,'move_arm_ms',0,'activate_magnet_ms',0));
    fid = fopen(path,'w'); assert(fid >= 0);
    fwrite(fid,jsonencode(data),'char'); fclose(fid);
    cleanup = onCleanup(@() delete(path));
    original_json = fileread(path);
    cfg = ConfigManager(path); original_alignment = cfg.rotation_alignment;
    gs = GameState(cfg);
    bc = BoardController(gs,cfg,'synthetic'); vs = VisionSystem(gs,cfg);
    verifyTrue(t,bc.is_simulation); verifyFalse(t,cfg.simulation);
    initial = {'empty','red','blue','green','yellow','black'};
    bc.set_board_colors(initial);
    ex = MoveExecutor(bc,vs,gs,cfg);
    ex.perform_single_transfer(2,1,'red',0,bc.background_frame,initial);
    verifyEqual(t,cfg.rotation_alignment,original_alignment);
    verifyEqual(t,fileread(path),original_json);
end

function testDuplicateReferenceFinalWorldLayout(t)
    % Already aligned physical target has a lower-index duplicate reference.
    % Final orientation must use the complete requested layout.
    cases = {{'red','red','blue','empty','empty','empty'}, ...
             {'empty','empty','red','blue','empty','empty'}, ...
             {'red','empty','red','empty','red','empty'}};
    references = {'red','empty','red'};
    for c = 1:numel(cases)
        [ex,rig,~] = fixture();
        rig.colors = cases{c};
        desired = circshift(rig.colors,-1);
        res = struct('steps',[],'reference_washer',references{c});
        report = ex.execute_solution(res,rig.colors,desired);
        verifyEqual(t,report.final_slot_colors,desired);
        verifyEqual(t,report.transfers_executed,0);
    end
    [ex,rig,~] = fixture();
    rig.colors = {'empty','red','red','blue','empty','empty'};
    initial = rig.colors;
    desired = {'red','blue','empty','empty','empty','red'};
    names = {'x0','x60','x120','x180','x240','x300'};
    cfg = struct('initial_position',cell2struct(initial,names,2), ...
                 'final_position',cell2struct(desired,names,2));
    for reference = {'red','empty'}
        rig.colors = initial; rig.offset_deg = 0;
        opts = struct('reference_washer',reference{1});
        evalc('solution = washer_algorithm(cfg,''LOW'',opts);');
        report = ex.execute_solution(solution,initial,desired);
        verifyEqual(t,report.final_slot_colors,desired);
    end

end
