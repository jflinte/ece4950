function test_app_cancellation
% Window closure at pickup/drop callbacks and the initial UI yield boundary.
    for close_phase = {'alignment','pickup','drop'}
        [fig,gs] = app('synthetic'); u = fig.UserData; bc = u.boardController;
        u.configManager.simulation_timing = struct('rotate_board_ms',0,'move_arm_ms',0,'activate_magnet_ms',0);
        u.configManager.board_geometry.reference_axis_deg = 0;
        u.load_template_fn(); seen = 0; commands_at_close = {};
        u.moveExecutor.frame_update_callback = @testCloseAtFrame;
        output = evalc('u.solve_board_fn();');
        assert(~isvalid(fig) && seen > 0,'Expected closure during %s (seen %d). Solve output: %s',close_phase{1},seen,output);
        assert(isequal(bc.command_log,commands_at_close),'Commands continued after UI closure');
        assert(~isfield(gs.solve_result,'execution_report'),'Closed UI published successful execution');
        assert(contains(output,'cancelled'),'Cancellation must be distinct from solver failure');
        if strcmp(close_phase{1},'pickup')
            assert(numel(commands_at_close)==4,'Reproduce close after the four pickup commands');
            assert(bc.is_magnet_on && ~strcmp(bc.held_washer,'empty') && strcmp(bc.arm_position,'up'));
        elseif strcmp(close_phase{1},'alignment')
            assert(isempty(commands_at_close),'Initial alignment closure must issue no commands');
        else
            assert(~bc.is_magnet_on && strcmp(bc.held_washer,'empty') && strcmp(bc.arm_position,'up'));
        end
        u.solve_board_fn();
    end
    [fig,gs] = app('synthetic'); u = fig.UserData; bc = u.boardController;
    u.load_template_fn();
    close_timer = timer('StartDelay',0,'TimerFcn',@testCloseAtInitialYield);
    start(close_timer);
    u.solve_board_fn(); stop(close_timer); delete(close_timer);
    assert(~isvalid(fig) && isempty(bc.command_log));
    assert(~isfield(gs.solve_result,'execution_report'));
    fprintf('test_app_cancellation: all closure assertions passed.\n');

    function testCloseAtFrame(varargin)
        seen = seen + 1;
        phase = close_phase{1};
        transfer_done = ~isempty(bc.command_log) && strcmp(bc.command_log{end}.action,'move_arm') && ...
            strcmp(bc.command_log{end}.value,'up');
        should_close = strcmp(phase,'alignment') || ...
            (transfer_done && strcmp(phase,'pickup') && bc.is_magnet_on) || ...
            (transfer_done && strcmp(phase,'drop') && ~bc.is_magnet_on);
        if should_close
            close(fig); commands_at_close = bc.command_log;
        end
    end
    function testCloseAtInitialYield(varargin)
        if isvalid(fig), close(fig); end
    end
end
