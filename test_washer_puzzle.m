function test_washer_puzzle()
% TEST_WASHER_PUZZLE Automated unit and integration test suite for solve_washer_puzzle.
%
% Runs comprehensive checks ensuring:
% 1. Fidelity to README.md scoring, Table 1, and intermediate states 1-5.
% 2. Solve timing tracking.
% 3. Verbosity levels (LOW, MEDIUM, HIGH).
% 4. In-memory struct configs and edge cases (already solved, overrides).
% 5. Error handling for invalid parameters.

    fprintf('====================================================\n');
    fprintf('  RUNNING WASHER PUZZLE SOLVER TEST SUITE\n');
    fprintf('====================================================\n\n');

    tests_run = 0;
    tests_passed = 0;

    %% Test 1: README Worked Example Validation
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing config_template.json with README requirements...\n', tests_run);
    
    res = solve_washer_puzzle('config_template.json', 'HIGH');
    
    % Verify timing
    assert(res.solve_time_seconds > 0, 'Solve time should be greater than 0.');
    assert(res.solve_time_ms == res.solve_time_seconds * 1000, 'Solve time ms conversion mismatch.');
    
    % Verify Reference Washer Selection
    assert(strcmp(res.reference_washer, 'red'), 'Reference washer should be red.');
    assert(res.reference_score == 2, 'Reference score for red should be 2.');
    
    % Verify Step 1 Candidate Evaluations
    s1 = res.steps(1);
    assert(strcmp(s1.chosen_washer, 'blue'), 'Step 1 chosen washer must be blue.');
    assert(s1.cost_breakdown.total_cost == 6, 'Step 1 total cost for blue must be 6.');
    assert(s1.cost_breakdown.empty_final == 0, 'Step 1 blue empty_final must be 0.');
    assert(s1.cost_breakdown.final_to_empty == 0, 'Step 1 blue final_to_empty must be 0.');
    assert(s1.cost_breakdown.start_to_init == 2, 'Step 1 blue start_to_init must be 2.');
    assert(s1.cost_breakdown.init_to_final == 2, 'Step 1 blue init_to_final must be 2.');
    assert(s1.cost_breakdown.magnet_cost == 2, 'Step 1 blue magnet_cost must be 2.');

    % Verify Step 1 other candidates matching Table 1
    c_evals = s1.candidate_evaluations;
    w_names = {c_evals.washer};
    
    % Green in Step 1
    g_idx = find(strcmp(w_names, 'green'), 1);
    assert(c_evals(g_idx).empty_final == 1, 'Green Step 1 empty_final should be 1');
    assert(c_evals(g_idx).final_to_empty == 1, 'Green Step 1 final_to_empty should be 1');
    assert(c_evals(g_idx).start_to_init == 1, 'Green Step 1 start_to_init should be 1');
    assert(c_evals(g_idx).init_to_final == 2, 'Green Step 1 init_to_final should be 2');
    assert(c_evals(g_idx).magnet_cost == 4, 'Green Step 1 magnet_cost should be 4');
    assert(c_evals(g_idx).total_cost == 9, 'Green Step 1 total_cost should be 9');

    % Yellow in Step 1
    y_idx = find(strcmp(w_names, 'yellow'), 1);
    assert(c_evals(y_idx).empty_final == 1, 'Yellow Step 1 empty_final should be 1');
    assert(c_evals(y_idx).final_to_empty == 1, 'Yellow Step 1 final_to_empty should be 1');
    assert(c_evals(y_idx).start_to_init == 1, 'Yellow Step 1 start_to_init should be 1');
    assert(c_evals(y_idx).init_to_final == 2, 'Yellow Step 1 init_to_final should be 2');
    assert(c_evals(y_idx).magnet_cost == 4, 'Yellow Step 1 magnet_cost should be 4');
    assert(c_evals(y_idx).total_cost == 9, 'Yellow Step 1 total_cost should be 9');

    % Red and Black should be locked
    r_idx = find(strcmp(w_names, 'red'), 1);
    b_idx = find(strcmp(w_names, 'black'), 1);
    assert(c_evals(r_idx).is_locked == true, 'Red should be locked');
    assert(c_evals(b_idx).is_locked == true, 'Black should be locked');

    % Verify intermediate states matching lines 70-74 of README
    expected_states = {
        'black->red->blue->green->empty->yellow'
        'black->red->empty->green->blue->yellow'
        'black->red->yellow->green->blue->empty'
        'black->red->yellow->empty->blue->green'
        'black->red->empty->yellow->blue->green'
    };
    assert(length(res.state_history) == 5, 'Must have exactly 5 intermediate states.');
    for i = 1:5
        assert(strcmp(res.state_history{i}, expected_states{i}), ...
            sprintf('State %d mismatch: expected "%s", got "%s"', ...
            i, expected_states{i}, res.state_history{i}));
    end

    assert(res.is_solved == true, 'Puzzle must be solved.');
    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 2: Verbosity Levels
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing verbosity modes (LOW, MEDIUM, HIGH)...\n', tests_run);
    
    % Test LOW
    res_low = solve_washer_puzzle('config_template.json', 'LOW');
    assert(res_low.is_solved, 'LOW verbosity solve failed.');
    
    % Test MEDIUM
    res_med = solve_washer_puzzle('config_template.json', 'MEDIUM');
    assert(res_med.is_solved, 'MEDIUM verbosity solve failed.');
    
    % Case-insensitive verbosity
    res_case = solve_washer_puzzle('config_template.json', 'low');
    assert(strcmp(res_case.verbosity, 'LOW'), 'Verbosity should be normalized to uppercase.');
    
    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 3: Already-Solved Board Configuration
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing already-solved configuration...\n', tests_run);
    
    % Config where initial equals final
    cfg_solved = struct();
    cfg_solved.initial_position = struct('x0', 'blue', 'x60', 'green', 'x120', 'black', ...
                                         'x180', 'red', 'x240', 'empty', 'x300', 'yellow');
    cfg_solved.final_position = struct('x0', 'blue', 'x60', 'green', 'x120', 'black', ...
                                       'x180', 'red', 'x240', 'empty', 'x300', 'yellow');
    
    res_already = solve_washer_puzzle(cfg_solved, 'LOW');
    assert(res_already.is_solved == true, 'Already-solved board should be solved.');
    assert(res_already.total_steps == 0, 'Already-solved board should require 0 steps.');
    assert(res_already.total_cost == 0, 'Already-solved board should have 0 total cost.');
    assert(res_already.reference_score == 6, 'All 6 positions should match initially.');
    
    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 4: Custom Reference Washer Override
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing custom reference washer override...\n', tests_run);
    
    opts = struct('reference_washer', 'blue');
    res_custom = solve_washer_puzzle('config_template.json', 'LOW', opts);
    assert(strcmp(res_custom.reference_washer, 'blue'), 'Reference washer should be blue.');
    assert(res_custom.is_solved == true, 'Puzzle should be solved with custom reference.');
    
    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 5: Error Handling
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing error handling for invalid inputs...\n', tests_run);
    
    % Non-existent file
    err_caught = false;
    try
        solve_washer_puzzle('non_existent_file.json');
    catch ME
        if strcmp(ME.identifier, 'solve_washer_puzzle:FileNotFound')
            err_caught = true;
        end
    end
    assert(err_caught, 'Should throw FileNotFound error for missing config file.');

    % Invalid verbosity
    err_caught = false;
    try
        solve_washer_puzzle('config_template.json', 'VERBOSE_SUPER');
    catch ME
        if strcmp(ME.identifier, 'solve_washer_puzzle:InvalidVerbosity')
            err_caught = true;
        end
    end
    assert(err_caught, 'Should throw InvalidVerbosity error for unrecognized verbosity.');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Summary
    fprintf('====================================================\n');
    fprintf('  RESULTS: %d of %d tests passed successfully!\n', tests_passed, tests_run);
    fprintf('====================================================\n');
end
