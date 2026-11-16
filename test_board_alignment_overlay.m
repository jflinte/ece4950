function tests = test_board_alignment_overlay
    tests = functiontests(localfunctions);
end

function testConfigDefaultsCopyAndValidation(t)
    cfg = ConfigManager(struct());
    verifyTrue(t, cfg.app_ui.enable_background_capture);
    verifyTrue(t, cfg.app_ui.enable_reference_drag);
    cfg = ConfigManager(struct('app_ui', struct('enable_reference_drag', false)));
    copy = ConfigManager(cfg);
    verifyFalse(t, copy.app_ui.enable_reference_drag);
    verifyTrue(t, copy.app_ui.enable_background_capture);
    for bad = {1, 'false', [], [true false], struct()}
        verifyError(t, @() ConfigManager(struct('app_ui', ...
            struct('enable_reference_drag', bad{1}))), 'ConfigManager:InvalidAppUI');
    end
    verifyError(t, @() ConfigManager(struct('app_ui', false)), 'ConfigManager:InvalidAppUI');
end

function testOverlayGeometryAndStableHandles(t)
    fig = uifigure('Visible', 'off');
    cleanup = onCleanup(@() delete(fig)); %#ok<NASGU>
    ax = uiaxes(fig); ax.YDir = 'reverse';
    cfg = ConfigManager(struct());
    overlay = BoardAlignmentOverlay(ax, [480 640], cfg.board_geometry);
    ref = overlay.Reference;
    verifyNumElements(t, overlay.Notches, 6);
    for reference = [0 90 180 270 300 359.9]
        overlay.setAngle(reference);
        verifyEqual(t, ref, overlay.Reference);
        root = [ref.XData(1), ref.YData(1)];
        tip = [ref.XData(2), ref.YData(2)];
        verifyEqual(t, root, [320 240]);
        verifyEqual(t, mod(atan2d(-(tip(2)-240), tip(1)-320),360), reference, 'AbsTol',1e-9);
        for k = 1:6
            mark = overlay.Notches(k);
            center = [mean(mark.XData), mean(mark.YData)];
            angle = mod(image_processing.calculate_angle(tip,root,center),360);
            verifyEqual(t, mod(angle-cfg.board_geometry.angles(k)+180,360)-180, 0, 'AbsTol',1e-9);
            edge = [diff(mark.XData(1:2)), diff(mark.YData(1:2))];
            verifyEqual(t, dot(edge,center-root), 0, 'AbsTol',1e-8);
            verifyLessThan(t, mark.FaceAlpha, 1);
        end
    end
end

function testFlagsAndDragInvalidateRead(t)
    for capture = [false true]
        for drag = [false true]
            cfg = ConfigManager('synthetic');
            cfg.app_ui = struct('enable_background_capture',capture,'enable_reference_drag',drag);
            fig = app(cfg);
            cleanup = onCleanup(@() closeIfValid(fig));
            u = fig.UserData;
            verifyEqual(t, strcmp(u.btn_capture.Visible,'on'), capture);
            verifyEqual(t, strcmp(u.btn_capture.Enable,'on'), capture);
            if ~capture
                old = u.boardController.background_frame;
                u.boardController.cam = struct('snapshot',@() error('Unexpected acquisition'));
                u.capture_background_fn();
                verifyEqual(t, u.boardController.background_frame,old);
            end
            u.load_template_fn();
            desired = u.table.Data(:,3);
            oldAngle = cfg.board_geometry.reference_axis_deg;
            ref = findall(fig,'Tag','boardReference');
            if drag
                verifyNotEmpty(t,ref.ButtonDownFcn);
                ref.ButtonDownFcn(ref,[]);
            else
                verifyEmpty(t,ref.ButtonDownFcn);
                u.start_reference_drag_fn();
            end
            u.move_reference_drag_fn([320 240]);
            u.move_reference_drag_fn([-5 240]);
            verifyEqual(t,cfg.board_geometry.reference_axis_deg,oldAngle);
            output = evalc('u.move_reference_drag_fn([420 240]);');
            if drag
                verifyEqual(t, cfg.board_geometry.reference_axis_deg,0);
                verifyTrue(t, all(strcmp(u.table.Data(:,2),'Not Read')));
                verifyEqual(t, u.table.Data(:,3),desired);
                verifyNotEmpty(t, strfind(output,'Reference angle')); %#ok<STRIFCND>
                output = evalc('u.solve_board_fn();');
                verifyNotEmpty(t,strfind(output,'READ BOARD')); %#ok<STRIFCND>
            else
                verifyEqual(t,cfg.board_geometry.reference_axis_deg,oldAngle);
                verifyEmpty(t,output);
            end
            fig.WindowButtonUpFcn(fig,[]);
            angle = cfg.board_geometry.reference_axis_deg;
            u.move_reference_drag_fn([320 140]);
            verifyEqual(t,cfg.board_geometry.reference_axis_deg,angle);
            fig.WindowButtonMotionFcn(fig,[]);
            u.table.Data(:,2) = repmat({'Not Read'},6,1);
            evalc('u.solve_board_fn();');
            verifyEqual(t,strcmp(u.btn_capture.Enable,'on'),capture);
            clear cleanup;
        end
    end
end

function testSolveCancelsAndGuardsDrag(t)
    cfg = ConfigManager('synthetic');
    cfg.board_geometry.reference_axis_deg = 0;
    cfg.simulation_timing = struct('rotate_board_ms',0,'move_arm_ms',0,'activate_magnet_ms',0);
    fig = app(cfg);
    cleanup = onCleanup(@() closeIfValid(fig)); %#ok<NASGU>
    u = fig.UserData;
    u.load_template_fn();
    u.start_reference_drag_fn();
    u.moveExecutor.frame_update_callback = @(~,~) assertReferenceLocked(fig);
    evalc('u.solve_board_fn();');
    verifyGreaterThan(t,u.gameState.solve_result.execution_report.verifications_passed,0);
    u.move_reference_drag_fn([320 140]);
    verifyEqual(t,cfg.board_geometry.reference_axis_deg,0);
end

function assertReferenceLocked(fig)
    u = fig.UserData;
    u.start_reference_drag_fn();
    u.move_reference_drag_fn([320 140]);
    assert(u.configManager.board_geometry.reference_axis_deg == 0);
end

function closeIfValid(fig)
    if isvalid(fig), close(fig); end
end
