function tests = test_app_ui_config
    tests = functiontests(localfunctions);
end

function testLegacyFlagsDefaultOff(t)
    cfg = ConfigManager(struct('app_ui', struct('enable_background_capture', false)));
    verifyEqual(t, cfg.app_ui.enable_arm_toggle, false);
    verifyEqual(t, cfg.app_ui.enable_alignment_vector, false);
end

function testFlagsAreIndependentAndSurviveCopy(t)
    cfg = ConfigManager(struct('app_ui', struct('enable_arm_toggle', true)));
    copied = ConfigManager(cfg);
    verifyEqual(t, copied.app_ui.enable_arm_toggle, true);
    verifyEqual(t, copied.app_ui.enable_alignment_vector, false);
    cfg = ConfigManager(struct('app_ui', struct('enable_alignment_vector', true)));
    copied = ConfigManager(cfg);
    verifyEqual(t, copied.app_ui.enable_arm_toggle, false);
    verifyEqual(t, copied.app_ui.enable_alignment_vector, true);
end

function testFlagsRequireBooleanScalars(t)
    for flag = {'enable_arm_toggle', 'enable_alignment_vector'}
        for value = {1, 'true', [true false], []}
            input = struct('app_ui', struct(flag{1}, value{1}));
            verifyError(t, @() ConfigManager(input), 'ConfigManager:InvalidAppUI');
        end
    end
end

function testShippedConfigsEnableBothFlags(t)
    for filename = {'configs/app/config_main.json', 'configs/app/config_simulation.json'}
        raw = jsondecode(fileread(filename{1}));
        cfg = ConfigManager(filename{1});
        for flag = {'enable_arm_toggle', 'enable_alignment_vector'}
            key = flag{1};
            verifyEqual(t, raw.app_ui.(key), true);
            verifyEqual(t, cfg.app_ui.(key), raw.app_ui.(key));
        end
    end
end
