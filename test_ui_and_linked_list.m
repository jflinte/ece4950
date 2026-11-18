function test_ui_and_linked_list()
% TEST_UI_AND_LINKED_LIST Automated unit and integration test suite for Issue #3.
%
% Comprehensive verification of:
% 1. GameState pair formatting, parsing, and dynamic available color pool
% 2. Circular linked list generation & node traversal (to_circular_linked_list)
% 3. Simplified UI layout and headers (BOARD CONFIGURATION / BOARD CONTROL)
% 4. Dynamic "Select Washer" dropdown allocation & deterministic autofill
% 5. End-to-end solver integration, terminal output, and SOLVE BOARD button state

    fprintf('====================================================\n');
    fprintf('  RUNNING UI AND LINKED LIST TEST SUITE (ISSUE #3)\n');
    fprintf('====================================================\n\n');

    tests_run = 0;
    tests_passed = 0;

    %% Test 1: GameState Pair Formatting, Parsing & Available Color Pool
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing GameState formatting, parsing, and get_available_colors...\n', tests_run);

    % Canonical formatting '(color, angle)'
    assert(strcmp(GameState.format_pair('red', 0), '(red, 0)'), 'format_pair failed for red at 0°');
    assert(strcmp(GameState.format_pair('GREEN', 300), '(green, 300)'), 'format_pair failed case normalization for green at 300°');
    assert(strcmp(GameState.format_pair([], 240), '(empty, 240)'), 'format_pair failed for empty color at 240°');
    assert(strcmp(GameState.format_pair('empty', 240), '(empty, 240)'), 'format_pair failed for literal empty string at 240°');

    % Canonical and plain color parsing
    [c1, a1] = GameState.parse_pair('(red, 0)');
    assert(strcmp(c1, 'red') && a1 == 0, 'parse_pair failed for (red, 0)');

    [c2, a2] = GameState.parse_pair('red', 60);
    assert(strcmp(c2, 'red') && a2 == 60, 'parse_pair failed for plain color "red" with default angle 60');

    [c_sel, a_sel] = GameState.parse_pair('Select Washer', 180);
    assert(strcmp(c_sel, 'empty') && a_sel == 180, 'parse_pair should treat "Select Washer" as unassigned/empty');

    % Default available colors: red, green, blue, yellow, black, empty
    gs_def = GameState();
    assert(isequal(gs_def.default_color_pool, {'red', 'green', 'blue', 'yellow', 'black', 'empty'}), ...
        'Default color pool must be red, green, blue, yellow, black, empty');

    [avail_init, rem_init] = GameState.get_available_colors({}, repmat({'Select Washer'}, 6, 1));
    assert(isequal(avail_init, {'Select Washer', 'red', 'green', 'blue', 'yellow', 'black', 'empty'}), ...
        'Initial available dropdown list mismatch');
    assert(numel(rem_init) == 6, 'Expected 6 remaining colors when none selected');

    % After selecting red and blue, they should no longer be in avail_list
    partial_new = {'red'; 'blue'; 'Select Washer'; 'Select Washer'; 'Select Washer'; 'Select Washer'};
    [avail_part, rem_part] = GameState.get_available_colors({}, partial_new);
    assert(isequal(avail_part, {'Select Washer', 'green', 'yellow', 'black', 'empty'}), ...
        'Dynamic available color list failed to remove used colors red and blue');
    assert(numel(rem_part) == 4, 'Expected 4 remaining colors');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 2: Circular Linked List Generation (to_circular_linked_list)
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing circular linked list generation and cyclic node traversal...\n', tests_run);

    expected_colors = {'empty', 'yellow', 'black', 'red', 'blue', 'green'};
    expected_angles = [0, 60, 120, 180, 240, 300];

    % 1. Plain color cell array (used in simplified UI table)
    plain_input = {'empty', 'yellow', 'black', 'red', 'blue', 'green'};
    ll = GameState.to_circular_linked_list(plain_input);
    assert(isequal(ll.colors, expected_colors), 'll.colors mismatch');
    assert(isequal(ll.angles, expected_angles), 'll.angles mismatch');

    % 2. 3-column UI table {POS, CURRENT, NEW CONFIG} with color-only entries
    table_cells = [{'0°'; '60°'; '120°'; '180°'; '240°'; '300°'}, ...
                   {'empty'; 'yellow'; 'black'; 'red'; 'blue'; 'green'}, ...
                   {'blue'; 'green'; 'black'; 'red'; 'empty'; 'yellow'}];
    ll_col2 = GameState.to_circular_linked_list(table_cells, expected_angles, 2);
    assert(isequal(ll_col2.colors, expected_colors), 'll_col2 (CURRENT) mismatch');

    ll_col3 = GameState.to_circular_linked_list(table_cells, expected_angles, 3);
    assert(isequal(ll_col3.colors, {'blue', 'green', 'black', 'red', 'empty', 'yellow'}), 'll_col3 (NEW CONFIG) mismatch');

    % Cyclic Node Traversal Verification
    assert(length(ll.nodes) == 6, 'Circular linked list must have exactly 6 nodes');
    assert(ll.nodes(6).next == 1, 'nodes(6).next must wrap cyclically to 1');
    assert(ll.nodes(1).prev == 6, 'nodes(1).prev must wrap cyclically to 6');

    for start_node = 1:6
        curr = start_node;
        for step = 1:6
            curr = ll.nodes(curr).next;
        end
        assert(curr == start_node, sprintf('6-step forward cycle from node %d did not return to origin', start_node));
    end

    % Arrow-separated chain string verification
    expected_chain = 'empty->yellow->black->red->blue->green';
    assert(strcmp(ll.chain, expected_chain), sprintf('ll.chain expected "%s", got "%s"', expected_chain, ll.chain));

    chain_relative = ll.get_chain_from('red', 'relative');
    assert(strcmp(chain_relative, 'black->red->blue->green->empty->yellow'), ...
        sprintf('Relative chain mismatch: got "%s"', chain_relative));

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 3: Simplified UI Layout & Component Verification (app('synthetic'))
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing simplified UI layout and headers (app(''synthetic''))...\n', tests_run);

    [fig, gs_app] = app('synthetic');
    assert(isvalid(fig), 'app figure was not created');
    cleanup_fig = onCleanup(@() close_safely(fig));

    % Verify panel headers: BOARD CONFIGURATION and BOARD CONTROL
    assert(isfield(fig.UserData, 'panel_left') && isvalid(fig.UserData.panel_left), 'panel_left missing');
    assert(strcmp(fig.UserData.panel_left.Title, 'BOARD CONFIGURATION'), ...
        sprintf('Expected left panel title "BOARD CONFIGURATION", got "%s"', fig.UserData.panel_left.Title));

    assert(isfield(fig.UserData, 'panel_right') && isvalid(fig.UserData.panel_right), 'panel_right missing');
    assert(strcmp(fig.UserData.panel_right.Title, 'BOARD CONTROL'), ...
        sprintf('Expected right panel title "BOARD CONTROL", got "%s"', fig.UserData.panel_right.Title));

    % Verify the solve label is the only label in the configuration panel.
    left_labels = findall(fig.UserData.panel_left, 'Type', 'uilabel');
    assert(isscalar(left_labels) && isequal(left_labels, fig.UserData.solve_status), ...
        'Left panel should contain only the solve status label');

    right_subpanels = findall(fig.UserData.panel_right, 'Type', 'uipanel');
    % panel_right itself is returned by findall, so check children panels
    child_panels = setdiff(right_subpanels, fig.UserData.panel_right);
    assert(isempty(child_panels), 'Right panel should not contain a VIDEO STREAM subpanel');

    right_labels = findall(fig.UserData.panel_right, 'Type', 'uilabel');
    assert(isscalar(right_labels) && isequal(right_labels, fig.UserData.capture_status), ...
        'Right panel should contain only the background capture status label, without solver status');

    % Verify 3-column table headers: POS, CURRENT CONFIG, NEW CONFIG
    uit = fig.UserData.table;
    assert(isvalid(uit), 'uitable handle is invalid');
    status = fig.UserData.solve_status;
    diagnostics_area = fig.UserData.solve_diagnostics;
    assert(status.Position(2) + status.Position(4) <= uit.Position(2), 'Status must sit below the table');
    assert(diagnostics_area.Position(2) + diagnostics_area.Position(4) <= status.Position(2), ...
        'Error paragraphs must sit below the status');
    assert(strcmp(diagnostics_area.Editable, 'off') && strcmp(diagnostics_area.Enable, 'on'), ...
        'Error paragraphs must be readable without being editable');
    assert(isequal(reshape(uit.ColumnName, 1, []), {'POS', 'CURRENT CONFIG', 'NEW CONFIG'}), ...
        'Table columns must be POS, CURRENT CONFIG, NEW CONFIG');
    assert(size(uit.Data, 1) == 6 && size(uit.Data, 2) == 3, 'Table must be 6x3');

    expected_pos_col = {'0°'; '60°'; '120°'; '180°'; '240°'; '300°'};
    assert(isequal(uit.Data(:, 1), expected_pos_col), 'Column 1 (POS) must list 0°..300°');
    assert(isequal(uit.ColumnEditable, [false, false, true]), 'ColumnEditable must be [false, false, true]');

    % Verify CURRENT initializes to "Not Read" (or valid color name) and NEW CONFIG initializes to "Select Washer"
    for r = 1:6
        assert(ismember(uit.Data{r, 2}, {'Not Read', 'red', 'green', 'blue', 'yellow', 'black', 'empty'}), ...
            sprintf('CURRENT row %d should initialize to "Not Read" or color name, got "%s"', r, uit.Data{r, 2}));
        assert(strcmp(uit.Data{r, 3}, 'Select Washer'), ...
            sprintf('NEW CONFIG row %d should initialize to "Select Washer", got "%s"', r, uit.Data{r, 3}));
    end

    % Verify Video Stream Axes & Action Buttons
    assert(isfield(fig.UserData, 'ax_video') && isvalid(fig.UserData.ax_video), 'Video axes missing');
    assert(isfield(fig.UserData, 'btn_read') && strcmp(fig.UserData.btn_read.Text, 'READ BOARD'), 'READ BOARD button mismatch');
    assert(isfield(fig.UserData, 'btn_solve') && strcmp(fig.UserData.btn_solve.Text, 'SOLVE BOARD'), 'SOLVE BOARD button mismatch');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 4: Dynamic "Select Washer" Dropdown & Deterministic Autofill
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing READ BOARD, dynamic dropdown list, and deterministic autofill...\n', tests_run);

    % Trigger READ BOARD on synthetic camera
    fig.UserData.read_board_fn();

    % Verify CURRENT column has 5 washer colors + 1 empty (plain color names only)
    current_col = uit.Data(:, 2);
    assert(sum(strcmp(current_col, 'empty')) == 1, 'Expected 1 empty slot in CURRENT');
    assert(sum(~strcmp(current_col, 'empty')) == 5, 'Expected 5 washers in CURRENT');
    assert(all(strcmp(uit.Data(:, 3), 'Select Washer')), 'NEW CONFIG should reset to "Select Washer" on READ BOARD');

    % Verify initial dropdown options in ColumnFormat{3}
    assert(isequal(uit.ColumnFormat{3}, {'Select Washer', 'red', 'green', 'blue', 'yellow', 'black', 'empty'}), ...
        'Initial ColumnFormat{3} should contain Select Washer + 5 colors + empty');

    % Select first 4 slots of NEW CONFIG and verify dropdown shrinks each time
    fig.UserData.select_new_washer_fn(1, 'blue');
    assert(strcmp(uit.Data{1, 3}, 'blue'), 'Slot 1 should be blue');
    assert(~ismember('blue', uit.ColumnFormat{3}), 'blue should be removed from available dropdown options');

    fig.UserData.select_new_washer_fn(2, 'green');
    assert(strcmp(uit.Data{2, 3}, 'green'), 'Slot 2 should be green');
    assert(~ismember('green', uit.ColumnFormat{3}), 'green should be removed from available dropdown options');

    fig.UserData.select_new_washer_fn(3, 'black');
    assert(strcmp(uit.Data{3, 3}, 'black'), 'Slot 3 should be black');

    fig.UserData.select_new_washer_fn(4, 'red');
    assert(strcmp(uit.Data{4, 3}, 'red'), 'Slot 4 should be red');
    % At this point 2 slots remain (rows 5 and 6) with 2 distinct colors left ('yellow', 'empty')
    assert(strcmp(uit.Data{5, 3}, 'Select Washer') && strcmp(uit.Data{6, 3}, 'Select Washer'), ...
        'Slots 5 and 6 should still be Select Washer when 2 distinct colors remain');

    % Selecting slot 5 ('empty') leaves only 1 color ('yellow') for slot 6 -> deterministic autofill!
    fig.UserData.select_new_washer_fn(5, 'empty');
    assert(strcmp(uit.Data{5, 3}, 'empty'), 'Slot 5 should be empty');
    assert(strcmp(uit.Data{6, 3}, 'yellow'), 'Slot 6 should deterministically autofill with "yellow"');
    assert(~any(strcmp(uit.Data(:, 3), 'Select Washer')), 'No "Select Washer" entries should remain after autofill');

    % Also test deterministic autofill when 2 slots remain of the SAME color type
    % (e.g. board with 4 washers and 2 'empty' spaces)
    fig.UserData.set_current_colors_fn({'red', 'green', 'blue', 'yellow', 'empty', 'empty'});
    fig.UserData.select_new_washer_fn(1, 'yellow');
    fig.UserData.select_new_washer_fn(2, 'blue');
    fig.UserData.select_new_washer_fn(3, 'green');
    % Selecting the 4th washer ('red') leaves 2 unassigned slots and 2 'empty' instances -> both autofill!
    fig.UserData.select_new_washer_fn(4, 'red');
    assert(strcmp(uit.Data{5, 3}, 'empty') && strcmp(uit.Data{6, 3}, 'empty'), ...
        'Slots 5 and 6 should both deterministically autofill with "empty" when 2 identical colors remain');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 5: End-to-End Solver Integration, Button Feedback & Terminal Output
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing SOLVE BOARD button feedback and terminal output...\n', tests_run);

    % Load standard template matching config_template.json (color names only)
    fig.UserData.load_template_fn();
    fig.UserData.configManager.simulation_timing = struct( ...
        'rotate_board_ms', 0, 'move_arm_ms', 0, 'activate_magnet_ms', 0);
    assert(isequal(uit.Data(:, 2), {'empty'; 'yellow'; 'black'; 'red'; 'blue'; 'green'}), 'Template CURRENT mismatch');
    assert(isequal(uit.Data(:, 3), {'blue'; 'green'; 'black'; 'red'; 'empty'; 'yellow'}), 'Template NEW CONFIG mismatch');

    % Capture terminal output while running solve_board_fn
    term_out = evalc('fig.UserData.solve_board_fn();');

    % Verify button state was disabled ("SOLVING...") during solve and restored after
    during_state = fig.UserData.last_solve_button_state_during_run;
    assert(strcmp(during_state.Enable, 'off'), 'SOLVE BOARD button must be disabled (Enable="off") while solving');
    assert(strcmp(during_state.Text, 'SOLVING...'), 'SOLVE BOARD button text must switch to "SOLVING..." while solving');
    assert(isequal(during_state.BackgroundColor, [0.6, 0.6, 0.6]), 'SOLVE BOARD button must be greyed out while solving');

    assert(strcmp(fig.UserData.btn_solve.Enable, 'on'), 'SOLVE BOARD button must be re-enabled after solving');
    assert(strcmp(fig.UserData.btn_solve.Text, 'SOLVE BOARD'), 'SOLVE BOARD button text must restore to "SOLVE BOARD"');

    % Verify terminal output contains linked list representations and solver results
    assert(contains(term_out, '[LINKED LIST STATE] Initial LL: empty->yellow->black->red->blue->green'), ...
        'Terminal output missing Initial LL representation');
    assert(contains(term_out, '[LINKED LIST STATE] Final LL:   blue->green->black->red->empty->yellow'), ...
        'Terminal output missing Final LL representation');
    assert(contains(term_out, 'SOLVE SUCCESS! Steps: 3 | Total Move Cost: 23'), ...
        'Terminal output missing SOLVE SUCCESS summary');

    % Verify GameState solve_result
    assert(gs_app.solve_result.is_solved == true, 'Solver failed to solve board');
    assert(gs_app.solve_result.total_steps == 3, 'Expected 3 steps');
    assert(gs_app.solve_result.total_cost == 23, 'Expected total cost 23');
    assert(contains(term_out, '[READ BOARD] Detection complete'), 'Solve must reread the board');
    assert(strcmp(fig.UserData.solve_status.Text, 'Board solved.'), 'Expected a visible success message');
    assert(isequal(uit.Data(:, 2), {'blue'; 'green'; 'black'; 'red'; 'empty'; 'yellow'}), ...
        'CURRENT CONFIG must reflect the observed solved board');
    assert(all(strcmp(uit.Data(:, 3), 'Select Washer')), 'Successful solve must reset the target');
    assert(strcmp(fig.UserData.solve_diagnostics.Visible, 'off'), 'Success should clear earlier errors');

    tests_passed = tests_passed + 1;
    fprintf('  -> PASSED\n\n');

    %% Test 6: Failed solver attempt still refreshes the board
    tests_run = tests_run + 1;
    fprintf('[Test %d] Testing board refresh after a solver error...\n', tests_run);
    fig.UserData.load_template_fn();
    expected_current = uit.Data(:, 2);
    uit.Data{1, 3} = 'green';
    failed_target = uit.Data(:, 3);
    term_out = evalc('fig.UserData.solve_board_fn();');
    assert(contains(term_out, '[READ BOARD] Detection complete'), 'Failed solve must reread the board');
    assert(isempty(fig.UserData.solve_status.Text), 'Failed solve must clear previous success');
    diagnostics = strjoin(string(fig.UserData.solve_diagnostics.Value), newline);
    assert(contains(diagnostics, 'washer_algorithm:ColorCountMismatch'), 'Expected the solver error in the UI');
    assert(isequal(uit.Data(:, 2), expected_current), 'Reread must restore the observed current layout');
    assert(isequal(uit.Data(:, 3), failed_target), 'Failed solve must preserve the target');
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
