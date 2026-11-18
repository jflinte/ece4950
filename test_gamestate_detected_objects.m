function test_gamestate_detected_objects()
% TEST_GAMESTATE_DETECTED_OBJECTS Detection normalization and board contracts.
    singleton = struct('color_name', 'red', 'angle', 120);
    expected = {'empty', 'empty', 'red', 'empty', 'empty', 'empty'};
    ll = GameState.to_circular_linked_list(singleton);
    assert(isequal(ll.colors, expected), ...
        'Singleton red detection at 120 degrees must occupy slot 3.');
    assert_detected_board(ll, expected);

    % Empty detection lists preserve the standard six empty slots.
    empty_colors = repmat({'empty'}, 1, 6);
    empty_inputs = {[], struct('color_name', {}, 'angle', {}), ...
        struct('color', {}, 'snapped_angle', {})};
    for k = 1:numel(empty_inputs)
        assert_detected_board(GameState.to_circular_linked_list(empty_inputs{k}), empty_colors);
    end

    % Both color and angle aliases use the existing parse/placement rules.
    variants = {struct('color', ' RED ', 'snapped_angle', 120), ...
        struct('color_name', 'red', 'snapped_angle', 120), ...
        struct('color', 'red', 'angle', 120), ...
        struct('color', 'red', 'color_name', 'blue', 'angle', 120, 'snapped_angle', 240), ...
        struct('color_name', 'red', 'angle', [], 'snapped_angle', 120), ...
        struct('color_name', 'red', 'angle', 119)};
    for k = 1:numel(variants)
        assert_detected_board(GameState.to_circular_linked_list(variants{k}), expected);
    end
    assert_detected_board(GameState.to_circular_linked_list( ...
        struct('color_name', 'red', 'angle', -240)), expected);
    assert_detected_board(GameState.to_circular_linked_list( ...
        struct('color_name', 'red')), {'red', 'empty', 'empty', 'empty', 'empty', 'empty'});

    detections = [singleton, struct('color_name', 'blue', 'angle', 300)];
    multiple = {'empty', 'empty', 'red', 'empty', 'empty', 'blue'};
    assert_detected_board(GameState.to_circular_linked_list(detections), multiple);
    assert_detected_board(GameState.to_circular_linked_list(detections.'), multiple);

    % GameState and solver conversion reach the detected_objects fallback.
    gs = GameState();
    gs.current_configuration = [];
    gs.desired_configuration = [];
    gs.detected_objects = singleton;
    assert_detected_board(GameState.to_circular_linked_list(gs), expected);
    [initial, final] = gs.update_linked_lists();
    assert_detected_board(initial, expected);
    assert_detected_board(final, empty_colors);
    cfg = gs.to_algorithm_config();
    assert(isequal(cfg.initial_position, initial.position_struct));
    assert(isequal(cfg.final_position, final.position_struct));

    % Existing explicit configuration precedence remains in place.
    gs.desired_configuration = {'green'};
    assert_detected_board(GameState.to_circular_linked_list(gs), ...
        {'green', 'empty', 'empty', 'empty', 'empty', 'empty'});
    gs.current_configuration = {'yellow'};
    assert_detected_board(GameState.to_circular_linked_list(gs), ...
        {'yellow', 'empty', 'empty', 'empty', 'empty', 'empty'});
    [initial, final] = gs.update_linked_lists();
    assert(strcmp(initial.colors{1}, 'yellow') && strcmp(final.colors{1}, 'green'));

    % Scalar angle maps, numeric-key Maps, cell vectors and UI tables retain shape.
    assert_detected_board(GameState.to_circular_linked_list(struct('x120', 'red')), expected);
    map = containers.Map(0:60:300, empty_colors);
    map(120) = 'red';
    assert_detected_board(GameState.to_circular_linked_list(map), expected);
    assert_detected_board(GameState.to_circular_linked_list(expected), expected);
    assert_detected_board(GameState.to_circular_linked_list(expected.'), expected);
    desired = {'blue', 'green', 'empty', 'yellow', 'black', 'red'};
    ui = [num2cell((0:60:300).'), expected.', desired.'];
    assert_detected_board(GameState.to_circular_linked_list(ui), expected);
    assert_detected_board(GameState.to_circular_linked_list(ui, 0:60:300, 3), desired);
    fprintf('PASS: GameState detected-object normalization and circular board contracts.\n');
end

function assert_detected_board(ll, colors)
    angles = 0:60:300;
    assert(isequal(ll.colors, colors) && isequal(ll.angles, angles));
    assert(numel(ll.nodes) == 6 && numel(ll.pairs) == 6);
    assert(strcmp(ll.chain, strjoin(colors, '->')));
    for k = 1:6
        next = 1 + mod(k, 6);
        prev = 1 + mod(k - 2, 6);
        assert(ll.nodes(k).index == k && ll.nodes(k).angle == angles(k));
        assert(strcmp(ll.nodes(k).color, colors{k}));
        assert(strcmp(ll.pairs{k}, GameState.format_pair(colors{k}, angles(k))));
        assert(strcmp(ll.nodes(k).pair, ll.pairs{k}));
        assert(ll.nodes(k).next == next && ll.nodes(k).prev == prev);
        assert(ll.nodes(k).next_angle == angles(next) && ll.nodes(k).prev_angle == angles(prev));
        assert(strcmp(ll.angle_map(angles(k)), colors{k}));
        assert(strcmp(ll.position_struct.(sprintf('x%d', angles(k))), colors{k}));
        cursor = k;
        for step = 1:6
            cursor = ll.nodes(cursor).next;
        end
        assert(cursor == k);
    end
    assert(strcmp(ll.get_chain_from(120), strjoin(colors([3:6, 1:2]), '->')));
end
