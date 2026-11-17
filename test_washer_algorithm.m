function test_washer_algorithm()
% TEST_WASHER_ALGORITHM Automated unit and integration test suite for washer_algorithm.
%
% Runs comprehensive checks ensuring:
% 1. Fidelity to README.md scoring, Table 1, and intermediate states 1-5.
% 2. Solve timing tracking.
% 3. Verbosity levels (LOW, MEDIUM, HIGH).
% 4. In-memory struct configs and edge cases (already solved, overrides).
% 5. Error handling for invalid parameters.

    fprintf('====================================================\n');
    fprintf('  RUNNING WASHER ALGORITHM TEST SUITE\n');
    fprintf('====================================================\n\n');

    tests_run = 0;
    tests_passed = 0;

    %% Test 1: README Worked Example Validation
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing config_template.json with README requirements...\n', tests_run);
    
    res = washer_algorithm('config_template.json', 'HIGH');
    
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

    assert(isequal({res.steps.chosen_washer},{'blue','green','yellow'}));
    assert(isequal(arrayfun(@(step) step.cost_breakdown.total_cost,res.steps),[6;11;6]));
    assert(res.total_cost == 23);
    replay_plan({'empty','yellow','black','red','blue','green'},res);
    assert(res.is_solved == true, 'Puzzle must be solved.');
    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 2: Verbosity Levels
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing verbosity modes (LOW, MEDIUM, HIGH)...\n', tests_run);
    
    % Test LOW
    res_low = washer_algorithm('config_template.json', 'LOW');
    assert(res_low.is_solved, 'LOW verbosity solve failed.');
    
    % Test MEDIUM
    res_med = washer_algorithm('config_template.json', 'MEDIUM');
    assert(res_med.is_solved, 'MEDIUM verbosity solve failed.');
    
    % Case-insensitive verbosity
    res_case = washer_algorithm('config_template.json', 'low');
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
    
    res_already = washer_algorithm(cfg_solved, 'LOW');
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
    res_custom = washer_algorithm('config_template.json', 'LOW', opts);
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
        washer_algorithm('non_existent_file.json');
    catch ME
        if strcmp(ME.identifier, 'washer_algorithm:FileNotFound')
            err_caught = true;
        end
    end
    assert(err_caught, 'Should throw FileNotFound error for missing config file.');

    % Invalid verbosity
    err_caught = false;
    try
        washer_algorithm('config_template.json', 'VERBOSE_SUPER');
    catch ME
        if strcmp(ME.identifier, 'washer_algorithm:InvalidVerbosity')
            err_caught = true;
        end
    end
    assert(err_caught, 'Should throw InvalidVerbosity error for unrecognized verbosity.');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Duplicate-color regression and independent numeric replay
    tests_run = tests_run + 1;
    initial = {'red','red','blue','empty','empty','empty'};
    desired = {'red','blue','empty','red','empty','empty'};
    cfg = duplicate_config(initial,desired);
    evalc('res_duplicate = washer_algorithm(cfg, ''LOW'');');
    replay_plan(initial,res_duplicate);
    assert(res_duplicate.total_steps <= 2);
    multisets = {[1 1 2 0 0 0],[1 1 2 2 0 0],[1 1 1 2 0 0],[1 1 1 0 0 0]};
    palette = {'empty','red','blue'};
    for m = 1:numel(multisets)
        initial = palette(multisets{m}+1);
        permutations = unique(perms(multisets{m}),'rows');
        references = unique(initial);
        for row = 1:size(permutations,1)
            cfg = duplicate_config(initial,palette(permutations(row,:)+1));
            for ref = 1:numel(references)
                opts = struct('reference_washer',references{ref});
                evalc('res_duplicate = washer_algorithm(cfg, ''LOW'', opts);');
                replay_plan(initial,res_duplicate);
            end
        end
        for shift = 0:5
            cfg = duplicate_config(initial,circshift(initial,shift));
            for ref = 1:numel(references)
                opts = struct('reference_washer',references{ref});
                evalc('res_duplicate = washer_algorithm(cfg, ''LOW'', opts);');
                replay_plan(initial,res_duplicate);
                assert(res_duplicate.total_steps == 0 && res_duplicate.total_cost == 0, ...
                    'Rigid duplicate-color rotations require no transfers.');
            end
        end
    end
    initial = repmat({'empty'},1,6);
    cfg = duplicate_config(initial,initial);
    evalc('res_duplicate = washer_algorithm(cfg, ''LOW'');');
    replay_plan(initial,res_duplicate);
    assert(res_duplicate.total_steps == 0);
    full = {'red','blue','green','yellow','black','white'};
    cfg = duplicate_config(full,full);
    evalc('res_duplicate = washer_algorithm(cfg, ''LOW'');');
    assert(res_duplicate.total_steps == 0);
    desired = full; desired([2 3]) = desired([3 2]);
    assert_solver_error(duplicate_config(full,desired),'washer_algorithm:NoEmptyBuffer');
    initial = {'red','red','blue','empty','empty','empty'};
    desired = {'red','blue','blue','empty','empty','empty'};
    assert_solver_error(duplicate_config(initial,desired),'washer_algorithm:ColorCountMismatch');
    tests_passed = tests_passed + 1;
    fprintf('  -> Duplicate-color multiset and replay checks PASSED\n');

    %% Summary
    fprintf('====================================================\n');
    fprintf('  RESULTS: %d of %d tests passed successfully!\n', tests_passed, tests_run);
    fprintf('====================================================\n');
end

function cfg = duplicate_config(initial,desired)
    names = {'x0','x60','x120','x180','x240','x300'};
    cfg = struct('initial_position',cell2struct(initial,names,2), ...
                 'final_position',cell2struct(desired,names,2));
end

function replay_plan(initial,result)
    % Reconstruct numeric records with executor nearest-empty semantics.
    board = initial; target = result.target_board;
    locked = strcmp(board,target) & ~strcmp(board,'empty');
    bound = nnz(~strcmp(board,target) & ~strcmp(board,'empty'));
    assert(result.is_solved && result.total_steps <= bound);
    for k = 1:numel(result.steps)
        before = locked;
        cb = result.steps(k).cost_breakdown;
        src = cb.current_pos; dst = cb.target_pos;
        assert(src ~= dst && strcmp(board{src},cb.washer));
        assert(~locked(src) && ~locked(dst),'Satisfied placement was moved.');
        if ~strcmp(board{dst},'empty')
            empties = find(strcmp(board,'empty'));
            distance = abs(dst-empties);
            [~,nearest] = min(min(distance,6-distance));
            buffer = empties(nearest);
            assert(strcmp(board{buffer},'empty'));
            board{buffer} = board{dst}; board{dst} = 'empty';
            assert(isequal(sort(board),sort(initial)));
        end
        assert(~strcmp(board{src},'empty') && strcmp(board{dst},'empty'));
        board{dst} = board{src}; board{src} = 'empty';
        locked = strcmp(board,target) & ~strcmp(board,'empty');
        assert(all(locked(before)) && nnz(locked) > nnz(before));
        assert(isequal(sort(board),sort(initial)));
        assert(numel(result.steps(k).candidate_evaluations) == 6);
    end
    assert(isequal(board,target) && isequal(board,result.final_board));
end

function assert_solver_error(cfg,identifier)
    caught = '';
    try
        evalc('washer_algorithm(cfg, ''LOW'');');
    catch exception
        caught = exception.identifier;
    end
    assert(strcmp(caught,identifier),'Expected %s, got %s.',identifier,caught);
end
