function test_gamestate_two_column_angles()
% TEST_GAMESTATE_TWO_COLUMN_ANGLES Numeric/text board table regression (#29).
    expected = {'red', 'blue', 'empty', 'empty', 'empty', 'empty'};
    ll = GameState.to_circular_linked_list({0, 'red'; 60, 'blue'});
    assert(isequal(ll.colors, expected), ...
        'Numeric angle-first table must place red at 0 and blue at 60 degrees.');
    assert(isequal(GameState.to_circular_linked_list( ...
        {'red', 0; 'blue', 60}).colors, expected), ...
        'Numeric color-first table must place red at 0 and blue at 60 degrees.');

    numeric_types = {'int8', 'uint8', 'int16', 'uint16', 'int32', ...
        'uint32', 'int64', 'uint64', 'single', 'double'};
    for k = 1:numel(numeric_types)
        numeric_table = {cast(0, numeric_types{k}), 'red'; ...
            cast(60, numeric_types{k}), 'blue'};
        assert(isequal(GameState.to_circular_linked_list(numeric_table).colors, expected));
        assert(isequal(GameState.to_circular_linked_list(numeric_table(:, [2, 1])).colors, expected));
    end

    degree = char(176);
    text_table = {['0' degree], 'red'; ['60' degree], 'blue'};
    assert(isequal(GameState.to_circular_linked_list(text_table).colors, expected));
    assert(isequal(GameState.to_circular_linked_list(text_table(:, [2, 1])).colors, expected));
    % Empty numeric cells remain empty colors beside text or numeric angles.
    empty_expected = {'empty', 'blue', 'empty', 'empty', 'empty', 'empty'};
    empty_tables = {{0, []; 60, 'blue'}, {'0', []; '60', 'blue'}, ...
        {['0' degree], []; ['60' degree], 'blue'}, ...
        {"0", []; "60", 'blue'}};
    for k = 1:numel(empty_tables)
        empty_table = empty_tables{k};
        assert(isequal(GameState.to_circular_linked_list(empty_table).colors, empty_expected), ...
            'Angle-first table must preserve empty numeric color cells.');
        assert(isequal(GameState.to_circular_linked_list(empty_table(:, [2, 1])).colors, empty_expected), ...
            'Color-first table must preserve empty numeric color cells.');
    end
    mixed_table = {0, 'red'; 'blue', ['60' degree]};
    assert(isequal(GameState.to_circular_linked_list(mixed_table).colors, expected));
    assert(isequal(GameState.to_circular_linked_list(mixed_table(:, [2, 1])).colors, expected));

    % Preserve absolute distance-to-slot placement, with no modular wrap.
    fractional = {29.5, 'red'; 30.5, 'blue'};
    nearest = expected;
    assert(isequal(GameState.to_circular_linked_list(fractional).colors, nearest));
    assert(isequal(GameState.to_circular_linked_list(fractional(:, [2, 1])).colors, nearest));
    boundary = GameState.to_circular_linked_list({-2, 'green'; 361, 'yellow'});
    assert(isequal(boundary.colors, {'green', 'empty', 'empty', 'empty', 'empty', 'yellow'}));
    % Equal distances select the first (lower-angle) slot, as min already does.
    assert(isequal(GameState.to_circular_linked_list({30, 'red'; 90, 'blue'}).colors, expected));

    invalid = {NaN, Inf, -Inf, complex(60, 1), [0, 60], [], zeros(2)};
    for k = 1:numel(invalid)
        for order = 1:2
            bad_table = {invalid{k}, 'red'; 60, 'blue'};
            if order == 2
                bad_table = bad_table(:, [2, 1]);
            end
            caught = false;
            try
                GameState.to_circular_linked_list(bad_table);
            catch err
                assert(strcmp(err.identifier, 'GameState:InvalidAngle'), ...
                    'Malformed numeric angle must raise GameState:InvalidAngle.');
                caught = true;
            end
            assert(caught, 'Malformed numeric angle must fail explicitly.');
        end
    end

    % Numeric branches must still parse the opposite value through parse_pair.
    pairs = {0, '(RED, 240)'; 60, 'Select Washer'};
    assert(isequal(GameState.to_circular_linked_list(pairs).colors, ...
        {'red', 'empty', 'empty', 'empty', 'empty', 'empty'}));
    assert(isequal(GameState.to_circular_linked_list(pairs(:, [2, 1])).colors, ...
        {'red', 'empty', 'empty', 'empty', 'empty', 'empty'}));

    colors = {'red', 'blue', 'green', 'yellow', 'black', 'empty'};
    assert(isequal(GameState.to_circular_linked_list(colors).colors, colors));
    assert(isequal(GameState.to_circular_linked_list(colors').colors, colors));
    ui_table = [num2cell((0:60:300)'), colors', fliplr(colors)'];
    assert(isequal(GameState.to_circular_linked_list(ui_table).colors, colors));
    assert(isequal(GameState.to_circular_linked_list(ui_table, [], 2).colors, colors));
    assert(isequal(GameState.to_circular_linked_list(ui_table, [], 3).colors, fliplr(colors)));

    assert(isequal(ll.angles, 0:60:300) && numel(ll.nodes) == 6);
    for k = 1:6
        next = 1 + mod(k, 6);
        prev = 1 + mod(k - 2, 6);
        assert(ll.nodes(k).next == next && ll.nodes(k).prev == prev);
        assert(ll.nodes(k).next_angle == ll.angles(next));
        assert(ll.nodes(k).prev_angle == ll.angles(prev));
        assert(strcmp(ll.nodes(k).color, expected{k}));
    end
    fprintf('PASS: GameState two-column numeric/text angles and compatibility.\n');
end
