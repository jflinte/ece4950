function test_modular_backend()
% TEST_MODULAR_BACKEND Automated unit and integration test suite for Issue #5.
%
% Comprehensive verification of:
% 1. JSON Configuration Loader (ConfigManager) & config_simulation.json
% 2. GameState single source of truth for washer colors & "Not Read" startup
% 3. Simulation mode random initialization, washer qualification, & warning on non-qualifying blobs
% 4. Error thrown when >= 6 washers are detected (VisionSystem:TooManyWashers)
% 5. SOLVE BOARD validation, 0° piece movement (rotate_board, activate_magnet, move_arm),
%    step-by-step CV verification, total solve time output, and table state reset
% 6. CV verification failure handling (VisionSystem:VerificationFailed)

    fprintf('====================================================\n');
    fprintf('  RUNNING MODULAR BACKEND TEST SUITE (ISSUE #5)\n');
    fprintf('====================================================\n\n');

    tests_run = 0;
    tests_passed = 0;

    %% Test 1: JSON Configuration Loader & configs/app/config_simulation.json
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing ConfigManager and configs/app/config_simulation.json...\n', tests_run);

    assert(exist(fullfile('configs', 'app', 'config_simulation.json'), 'file') == 2, ...
        'configs/app/config_simulation.json must exist');
    assert(exist(fullfile('configs', 'app', 'config_main.json'), 'file') == 2, ...
        'configs/app/config_main.json must exist');
    assert(exist(fullfile('configs', 'washer_algorithm', 'config_template.json'), 'file') == 2, ...
        'configs/washer_algorithm/config_template.json must exist');
    shipped = ConfigManager.load('configs/app/config_simulation.json');
    raw = jsondecode(fileread('configs/app/config_simulation.json'));
    assert(isequal(shipped.raw_data, raw), 'Shipped JSON loading must preserve raw calibration');
    for color = reshape(fieldnames(raw.canonical_colors), 1, [])
        rgb = raw.canonical_colors.(color{1});
        assert(isnumeric(rgb) && isreal(rgb) && numel(rgb) == 3 && ...
            all(isfinite(rgb)) && all(rgb >= 0 & rgb <= 255), 'Invalid shipped RGB calibration');
        assert(isequal(shipped.canonical_colors.(color{1}), reshape(rgb, 1, 3)), ...
            'Shipped canonical RGB must be preserved');
    end
    cfg_main = ConfigManager.load('config_main.json');
    assert(cfg_main.simulation == false, 'config_main.json must set simulation to false');
    assert(strcmp(cfg_main.execution_mode, 'hardware'), 'config_main.json execution_mode must be hardware');

    assert(shipped.simulation == true, 'config_simulation.json must enable simulation mode');
    assert(strcmp(shipped.execution_mode, 'simulation'), 'execution_mode must be "simulation"');

    % Stable integration inputs are independent of deployment calibration and defaults.
    cfg = ConfigManager.load(simulation_fixture());

    % Verify exact canonical RGB triplets
    assert(isequal(cfg.canonical_colors.red,    [160,  50,  35]), 'Canonical red RGB mismatch');
    assert(isequal(cfg.canonical_colors.green,  [100, 150, 140]), 'Canonical green RGB mismatch');
    assert(isequal(cfg.canonical_colors.blue,   [ 30,  50, 110]), 'Canonical blue RGB mismatch');
    assert(isequal(cfg.canonical_colors.yellow, [190, 160,  80]), 'Canonical yellow RGB mismatch');
    assert(isequal(cfg.canonical_colors.black,  [ 15,  15,  15]), 'Canonical black RGB mismatch');

    [c_mat, c_names] = cfg.get_color_matrix();
    expected_mat = [
        160,  50,  35;
        100, 150, 140;
         30,  50, 110;
        190, 160,  80;
         15,  15,  15
    ];
    assert(isequal(c_mat, expected_mat), 'get_color_matrix RGB matrix mismatch');
    assert(isequal(c_names, {'red', 'green', 'blue', 'yellow', 'black'}), 'get_color_matrix color names mismatch');

    % Verify washer qualification, CV parameters, and simulation timing defaults
    assert(cfg.washer_qualification.area_min == 3000, 'area_min mismatch');
    assert(cfg.washer_qualification.area_max == 6000, 'area_max mismatch');
    assert(cfg.washer_qualification.color_threshold == 60, 'color_threshold mismatch');
    assert(cfg.washer_qualification.max_washers == 5, 'max_washers must be 5');
    assert(cfg.cv_pipeline.diff_threshold == 40, 'diff_threshold mismatch');
    assert(cfg.cv_pipeline.smooth_width == 10, 'smooth_width mismatch');
    assert(strcmp(cfg.cv_pipeline.morph_shape, 'disk'), 'morph_shape mismatch');
    assert(abs(cfg.cv_pipeline.iou_threshold - 0.25) < 1e-6, 'iou_threshold mismatch');
    assert(cfg.simulation_timing.rotate_board_ms == 300, 'Default rotate_board_ms must be 300 ms');
    assert(cfg.simulation_timing.move_arm_ms == 300, 'Default move_arm_ms must be 300 ms');
    assert(cfg.simulation_timing.activate_magnet_ms == 10, 'Default activate_magnet_ms must be 10 ms');

    % Verify custom simulation timing overrides
    cfg_custom_time = ConfigManager(struct('simulation_timing', struct( ...
        'rotate_board_ms', 150, 'move_arm_ms', 120, 'activate_magnet_ms', 25)));
    assert(cfg_custom_time.simulation_timing.rotate_board_ms == 150, 'Custom rotate_board_ms failed');
    assert(cfg_custom_time.simulation_timing.move_arm_ms == 120, 'Custom move_arm_ms failed');
    assert(cfg_custom_time.simulation_timing.activate_magnet_ms == 25, 'Custom activate_magnet_ms failed');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 2: GameState Single Source of Truth & "Not Read" Startup State
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing GameState single source of truth and "Not Read" startup...\n', tests_run);

    [fig, gs] = app(cfg);
    assert(isvalid(fig), 'app figure failed to launch');
    cleanup_fig = onCleanup(@() close_safely(fig));

    uit = fig.UserData.table;
    assert(gs.config == cfg && fig.UserData.boardController.config == cfg && ...
        fig.UserData.visionSystem.config == cfg, 'State, renderer and vision must share the fixture');
    assert(isequal(gs.available_colors, expected_mat), 'GameState.available_colors must match ConfigManager');
    assert(isequal(gs.color_names, {'red', 'green', 'blue', 'yellow', 'black'}), 'GameState.color_names mismatch');

    % Verify CURRENT CONFIG defaults to "Not Read" prior to reading the board
    assert(all(strcmp(uit.Data(:, 2), 'Not Read')), 'CURRENT CONFIG must default to "Not Read" on startup');
    assert(gs.is_board_read() == false, 'is_board_read() should be false prior to READ BOARD');

    % Verify SOLVE BOARD alerts if board has not been read yet
    unread_solve_out = evalc('fig.UserData.solve_board_fn();');
    assert(contains(unread_solve_out, 'ALERT') && contains(unread_solve_out, 'READ BOARD'), ...
        'SOLVE BOARD should alert user when board has not been read yet');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 3: Simulation Random Initialization, Washer Qualification, & Overlay Filtering
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing random simulation board, non-qualifying blob warning, and valid overlays...\n', tests_run);

    bc = fig.UserData.boardController;
    assert(bc.is_simulation == true, 'BoardController must be in simulation mode');
    assert(numel(bc.world_slots) == 6, 'Simulated board must have 6 slots');
    assert(isempty(setxor(bc.world_slots, {'red', 'black', 'yellow', 'green', 'blue', 'empty'})), ...
        'Simulated board must initialize with a random permutation of the 5 default washers + 1 empty space');

    % Inject a non-qualifying object (too small area & non-washer magenta color)
    bc.injected_blobs = struct('x', 50, 'y', 50, 'radius', 15, 'rgb', [250, 20, 250]);

    read_out = evalc('fig.UserData.read_board_fn();');
    bc.injected_blobs = struct('x', {}, 'y', {}, 'radius', {}, 'rgb', {});

    % Verify terminal warning for non-qualifying object
    assert(contains(read_out, '[WARNING]') && contains(read_out, 'does not qualify as a washer'), ...
        'READ BOARD must print a warning when non-qualifying objects are detected');

    % Verify only the 5 valid washers are overlaid (2 handles per washer = 10 handles)
    overlays = fig.UserData.get_overlays_fn();
    assert(numel(overlays) == 10, ...
        sprintf('Expected 10 overlay handles (5 valid washers x 2), got %d', numel(overlays)));

    % Verify CURRENT CONFIG was populated with the 5 washers + 1 empty slot
    assert(gs.is_board_read() == true, 'is_board_read() must be true after READ BOARD');
    assert(isequal(uit.Data(:, 2), bc.world_slots'), 'CURRENT CONFIG must match simulated board slots');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 4: Error Thrown When >= 6 Washers Detected
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing error thrown when >= 6 washers are detected...\n', tests_run);

    vs = fig.UserData.visionSystem;
    frame_6_washers = bc.render_synthetic_board('live', {'red', 'green', 'blue', 'yellow', 'black', 'red'});

    caught_six_error = false;
    try
        vs.read_board(frame_6_washers, bc.background_frame, true);
    catch ME
        if strcmp(ME.identifier, 'VisionSystem:TooManyWashers')
            caught_six_error = true;
        end
    end
    assert(caught_six_error, 'VisionSystem.read_board must throw VisionSystem:TooManyWashers when >= 6 washers are detected');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 5: Incomplete NEW CONFIG Alert, 0° Piece Movement, CV Verification, & State Reset
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing SOLVE BOARD validation, 0° piece movement, CV verification, and state reset...\n', tests_run);

    % 1. Incomplete NEW CONFIG check
    fig.UserData.set_current_colors_fn({'empty', 'yellow', 'black', 'red', 'blue', 'green'});
    fig.UserData.select_new_washer_fn(1, 'blue');
    fig.UserData.select_new_washer_fn(2, 'green');
    incomplete_out = evalc('fig.UserData.solve_board_fn();');
    assert(contains(incomplete_out, 'ALERT') && contains(incomplete_out, 'NEW CONFIG'), ...
        'SOLVE BOARD must alert user if NEW CONFIG is incomplete');

    % 2. Full solve with piece movement and CV verification
    fig.UserData.load_template_fn();
    bc.command_log = {};

    solve_out = evalc('fig.UserData.solve_board_fn();');

    % Verify hardware functions were called and logged to terminal with configured timing
    assert(contains(solve_out, '[HARDWARE] rotate_board'), 'Missing rotate_board terminal output');
    assert(contains(solve_out, '[300 ms]'), 'Missing 300 ms timing in terminal output');
    assert(contains(solve_out, '[10 ms]'), 'Missing 10 ms timing in terminal output');
    assert(contains(solve_out, '[HARDWARE] move_arm(down)'), 'Missing move_arm(down) terminal output');
    assert(contains(solve_out, '[HARDWARE] activate_magnet(on)'), 'Missing activate_magnet(on) terminal output');
    assert(contains(solve_out, '[HARDWARE] activate_magnet(off)'), 'Missing activate_magnet(off) terminal output');
    assert(contains(solve_out, '[HARDWARE] move_arm(up)'), 'Missing move_arm(up) terminal output');

    % Verify CV verification ran after pickups and drops
    assert(contains(solve_out, '[CV VERIFICATION] Pickup of "blue" verified at 0°: slot reads "empty"'), ...
        'Missing post-pickup CV verification for blue');
    assert(contains(solve_out, '[CV VERIFICATION] Drop-off of "blue" verified at 0°: slot reads "blue"'), ...
        'Missing post-drop CV verification for blue');

    % Verify total solve time was printed to terminal
    assert(contains(solve_out, '[SOLVE BOARD] Total Solve Time:'), 'Missing Total Solve Time in terminal output');

    % Verify execution report in GameState
    exec_rep = gs.solve_result.execution_report;
    assert(exec_rep.transfers_executed == 4, sprintf('Expected 4 physical transfers, got %d', exec_rep.transfers_executed));
    assert(exec_rep.verifications_passed == 8, sprintf('Expected 8 CV verifications (4 pickups + 4 drops), got %d', exec_rep.verifications_passed));

    % Verify CURRENT CONFIG updated to the solved configuration and NEW CONFIG reset to "Select Washer"
    expected_final = {'blue'; 'green'; 'black'; 'red'; 'empty'; 'yellow'};
    assert(isequal(uit.Data(:, 2), expected_final), 'CURRENT CONFIG must update to the solved configuration');
    assert(all(strcmp(uit.Data(:, 3), 'Select Washer')), 'NEW CONFIG must reset to "Select Washer" after solve');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 6: CV Verification Error Handling on Mismatch
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing CV verification error and stop on state mismatch...\n', tests_run);

    frame_actual = bc.render_synthetic_board('live', {'empty', 'yellow', 'black', 'red', 'blue', 'green'});
    caught_verify_err = false;
    try
        vs.verify_slot_at_zero(frame_actual, bc.background_frame, 'red', 'Simulated Mismatch Test');
    catch ME
        if strcmp(ME.identifier, 'VisionSystem:VerificationFailed')
            caught_verify_err = true;
        end
    end
    assert(caught_verify_err, 'verify_slot_at_zero must throw VisionSystem:VerificationFailed on mismatch');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Cleanup Figure
    delete(cleanup_fig);

    %% Summary
    fprintf('====================================================\n');
    fprintf('  RESULTS: %d of %d tests passed successfully!\n', tests_passed, tests_run);
    fprintf('====================================================\n');
end

function close_safely(fig)
    if ~isempty(fig) && isvalid(fig)
        try
            close(fig);
        catch
            try
                delete(fig);
            catch
            end
        end
    end
end

function fixture = simulation_fixture()
% Complete deterministic calibration; expectations above are declared separately.
    fixture = struct();
    fixture.execution_mode = 'simulation';
    fixture.simulation = true;
    fixture.canonical_colors = struct('red', [160 50 35], 'green', [100 150 140], ...
        'blue', [30 50 110], 'yellow', [190 160 80], 'black', [15 15 15]);
    fixture.color_order = {'red', 'green', 'blue', 'yellow', 'black'};
    fixture.default_color_pool = {'red', 'green', 'blue', 'yellow', 'black', 'empty'};
    fixture.washer_qualification = struct('area_min', 3000, 'area_max', 6000, ...
        'color_threshold', 60, 'max_washers', 5);
    fixture.cv_pipeline = struct('diff_threshold', 40, 'smooth_width', 10, ...
        'morph_shape', 'disk', 'iou_threshold', 0.25);
    fixture.solver = struct('magnet_cost_per_activation', 2, 'verbosity', 'HIGH');
    fixture.arm_thresholds = struct('up_deg', 10, 'down_deg', 98);
    fixture.hardware_timing = struct('rotate_board_ms', 300, 'move_arm_ms', 300);
    fixture.simulation_timing = struct('rotate_board_ms', 300, ...
        'move_arm_ms', 300, 'activate_magnet_ms', 10);
    fixture.rotation_alignment = struct('tolerance_deg', 2, 'association_limit_deg', 20, ...
        'max_corrections', 3, 'max_correction_deg', 10, 'learning_rate', 0.2, ...
        'compensation_bound_deg', 10, 'positive_bias_deg', 0, 'negative_bias_deg', 0);
    fixture.board_geometry = struct('angles', [0 60 120 180 240 300], ...
        'reference_axis_deg', 120, 'image_width', 640, 'image_height', 480, ...
        'board_radius', 185, 'slot_radius', 110, 'washer_radius', 40, 'inner_hole_radius', 14);
    fixture.app_ui = struct('enable_background_capture', true, 'enable_reference_drag', true);
end
