function test_hardware_config()
% TEST_HARDWARE_CONFIG Validate actuator configuration without hardware.
    cfg = ConfigManager(struct());
    assert(isprop(cfg, 'arm_thresholds'), 'Arm thresholds must have defaults.');
    assert(isequal(cfg.arm_thresholds, struct('up_deg', 10, 'down_deg', 98)));
    default_timing = struct('rotate_board_ms', 300, 'move_arm_ms', 300, ...
        'activate_magnet_ms', 300);
    assert(isequal(cfg.hardware_timing, default_timing));
    default_retries = struct('pickup_retries',2,'vision_rechecks',3);
    assert(isequal(cfg.execution_retries,default_retries));
    override = ConfigManager(struct('execution_retries',struct('pickup_retries',0)));
    assert(override.execution_retries.pickup_retries == 0);
    assert(override.execution_retries.vision_rechecks == 3);
    copied_override = ConfigManager(override);
    assert(isequal(copied_override.execution_retries,override.execution_retries));
    for field = fieldnames(default_retries)'
        for value = {-1, 0.5, Inf, NaN, true, '2', [1 2], 1i, []}
            input = struct('execution_retries',struct(field{1},value{1}));
            assert_error(@() ConfigManager(input),'ConfigManager:InvalidExecutionRetries');
        end
    end
    assert_error(@() ConfigManager(struct('execution_retries',[])), ...
        'ConfigManager:InvalidExecutionRetries');

    for path = {'configs/app/config_main.json', 'configs/app/config_simulation.json'}
        raw = jsondecode(fileread(path{1}));
        % Shipped calibration is validated independently of constructor defaults.
        assert(isstruct(raw.arm_thresholds) && isscalar(raw.arm_thresholds));
        for field = {'up_deg', 'down_deg'}
            value = raw.arm_thresholds.(field{1});
            assert(isnumeric(value) && isreal(value) && isscalar(value) && ...
                isfinite(value) && value >= 0 && value <= 180);
        end
        assert(raw.arm_thresholds.up_deg ~= raw.arm_thresholds.down_deg);
        assert(isstruct(raw.hardware_timing) && isscalar(raw.hardware_timing));
        for field = {'rotate_board_ms', 'move_arm_ms'}
            value = raw.hardware_timing.(field{1});
            assert(isnumeric(value) && isreal(value) && isscalar(value) && ...
                isfinite(value) && value >= 0);
        end
        loaded = ConfigManager(path{1});
        assert(isequal(loaded.execution_retries,default_retries));
        assert(isequal(loaded.execution_retries,raw.execution_retries));
        assert(isequal(loaded.arm_thresholds, raw.arm_thresholds));
        expected_timing = raw.hardware_timing;
        if ~isfield(expected_timing, 'activate_magnet_ms')
            expected_timing.activate_magnet_ms = default_timing.activate_magnet_ms;
        end
        assert(isequal(loaded.hardware_timing, expected_timing));
    end

    custom = struct('arm_thresholds', struct('up_deg', 0, 'down_deg', 180), ...
        'hardware_timing', struct('rotate_board_ms', 0, 'move_arm_ms', 42.5, ...
            'activate_magnet_ms', 73.5), ...
        'simulation_timing', struct('rotate_board_ms', 17, 'move_arm_ms', 19));
    cfg = ConfigManager(custom);
    copied = ConfigManager(cfg);
    assert(isequal(copied.arm_thresholds, custom.arm_thresholds));
    assert(isequal(copied.hardware_timing, custom.hardware_timing));
    assert(cfg.simulation_timing.rotate_board_ms == 17 && cfg.simulation_timing.move_arm_ms == 19);
    assert(cfg.hardware_timing.rotate_board_ms == 0 && cfg.hardware_timing.move_arm_ms == 42.5);
    partial = ConfigManager(struct('arm_thresholds', struct('up_deg', 12.5), ...
        'hardware_timing', struct('move_arm_ms', 0), 'rotate_board_ms', 9));
    assert(partial.arm_thresholds.up_deg == 12.5 && partial.arm_thresholds.down_deg == 98);
    assert(partial.hardware_timing.rotate_board_ms == 300 && partial.hardware_timing.move_arm_ms == 0);
    assert(partial.simulation_timing.rotate_board_ms == 9);

    file = [tempname, '.json'];
    cleanup = onCleanup(@() delete(file));
    fid = fopen(file, 'w');
    fprintf(fid, '%s', jsonencode(custom));
    fclose(fid);
    loaded = ConfigManager(file);
    assert(isequal(loaded.arm_thresholds, custom.arm_thresholds));
    assert(isequal(loaded.hardware_timing, custom.hardware_timing));

    invalid_angles = {-1, 181, NaN, Inf, [10 20], [], 1+2i, '10', true};
    for field = {'up_deg', 'down_deg'}
        for i = 1:numel(invalid_angles)
            input = struct('arm_thresholds', struct(field{1}, invalid_angles{i}));
            assert_error(@() ConfigManager(input), 'ConfigManager:InvalidArmThresholds');
        end
    end
    assert_error(@() ConfigManager(struct('arm_thresholds', struct('up_deg', 98))), ...
        'ConfigManager:InvalidArmThresholds');
    for value = {[], 10, 'invalid', struct('up_deg', {10, 20})}
        assert_error(@() ConfigManager(struct('arm_thresholds', value{1})), ...
            'ConfigManager:InvalidArmThresholds');
    end
    invalid_delays = {-1, NaN, Inf, [10 20], [], 1+2i, '10', true};
    for field = fieldnames(default_timing)'
        for i = 1:numel(invalid_delays)
            input = struct('hardware_timing', struct(field{1}, invalid_delays{i}));
            assert_error(@() ConfigManager(input), 'ConfigManager:InvalidHardwareTiming');
        end
    end
    for value = {[], 10, 'invalid', struct('move_arm_ms', {10, 20})}
        assert_error(@() ConfigManager(struct('hardware_timing', value{1})), ...
            'ConfigManager:InvalidHardwareTiming');
    end
    cfg.arm_thresholds.up_deg = NaN;
    assert_error(@() ConfigManager(cfg), 'ConfigManager:InvalidArmThresholds');
    cfg.arm_thresholds.up_deg = 0;
    cfg.hardware_timing.move_arm_ms = -1;
    assert_error(@() ConfigManager(cfg), 'ConfigManager:InvalidHardwareTiming');
    fprintf('Hardware configuration tests passed.\n');
end

function assert_error(action, identifier)
    try
        action();
    catch err
        assert(strcmp(err.identifier, identifier), 'Expected %s, got %s.', identifier, err.identifier);
        return;
    end
    error('test_hardware_config:MissingError', 'Expected %s.', identifier);
end
