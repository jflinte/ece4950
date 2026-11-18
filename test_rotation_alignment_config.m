function tests = test_rotation_alignment_config
    tests = functiontests(localfunctions);
end

function testDefaultsPartialAndCopy(t)
    cfg = ConfigManager(struct());
    verifyEqual(t, cfg.rotation_alignment.tolerance_deg, 2);
    verifyEqual(t, cfg.rotation_alignment.max_corrections, 3);
    cfg = ConfigManager(struct('rotation_alignment', struct('positive_bias_deg', 1.25)));
    copy = ConfigManager(cfg);
    verifyEqual(t, copy.rotation_alignment, cfg.rotation_alignment);
    verifyEqual(t, copy.rotation_alignment.positive_bias_deg, 1.25);
    for path = {'configs/app/config_main.json','configs/app/config_simulation.json'}
        raw = jsondecode(fileread(path{1}));
        loaded = ConfigManager(path{1});
        verifyEqual(t, loaded.rotation_alignment.negative_bias_deg, raw.rotation_alignment.negative_bias_deg);
        verifyEqual(t, loaded.rotation_alignment.tolerance_deg, raw.rotation_alignment.tolerance_deg);
    end
end

function testOptionalFitTolerance(t)
    settings = struct('tolerance_deg',1,'fit_tolerance_deg',3);
    cfg = ConfigManager(struct('rotation_alignment',settings));
    verifyEqual(t,cfg.rotation_alignment.fit_tolerance_deg,3);
    copy = ConfigManager(cfg);
    verifyEqual(t,copy.rotation_alignment,cfg.rotation_alignment);
    settings.fit_tolerance_deg = 0;
    verifyError(t,@() ConfigManager(struct('rotation_alignment',settings)), ...
        'ConfigManager:InvalidRotationAlignment');
end

function testRejectsInvalidAlignment(t)
    bads = {struct('tolerance_deg',0), struct('tolerance_deg',NaN), ...
        struct('tolerance_deg',[1 2]), struct('association_limit_deg',30), ...
        struct('association_limit_deg',1), struct('max_corrections',1.5), ...
        struct('max_corrections',-1), struct('max_correction_deg',0), ...
        struct('max_correction_deg',21), struct('learning_rate',1.1), ...
        struct('learning_rate',-0.1), struct('compensation_bound_deg',21), ...
        struct('positive_bias_deg',11), struct('negative_bias_deg',Inf)};
    for k=1:numel(bads)
        verifyError(t, @() ConfigManager(struct('rotation_alignment',bads{k})), ...
            'ConfigManager:InvalidRotationAlignment');
    end
    verifyError(t, @() ConfigManager(struct('rotation_alignment',false)), ...
        'ConfigManager:InvalidRotationAlignment');
    cfg = ConfigManager(struct()); cfg.rotation_alignment.positive_bias_deg = 11;
    verifyError(t, @() ConfigManager(cfg), 'ConfigManager:InvalidRotationAlignment');
end

function testPersistOnlyBiasesAndReload(t)
    folder = tempname; mkdir(folder); cleanup = onCleanup(@() rmdir(folder,'s'));
    path = fullfile(folder,'hardware.json');
    data = struct('simulation',false,'other',42, ...
        'rotation_alignment',struct('tolerance_deg',2,'custom','keep'));
    write_json(path,data);
    cfg = ConfigManager(path);
    % Simulate a tuner edit after this instance loaded the file.
    data.rotation_alignment.tolerance_deg = 1.5;
    data.rotation_alignment.other_setting = 77;
    write_json(path,data);
    cfg.rotation_alignment.positive_bias_deg = -1.25;
    cfg.rotation_alignment.negative_bias_deg = 2.5;
    verifyTrue(t,cfg.persist_rotation_biases());
    saved = jsondecode(fileread(path));
    verifyEqual(t,saved.other,42);
    verifyEqual(t,saved.rotation_alignment.custom,'keep');
    verifyEqual(t,saved.rotation_alignment.other_setting,77);
    verifyEqual(t,saved.rotation_alignment.tolerance_deg,1.5);
    loaded = ConfigManager(path);
    verifyEqual(t,loaded.rotation_alignment.positive_bias_deg,-1.25);
    verifyEqual(t,loaded.rotation_alignment.negative_bias_deg,2.5);
    verifyEqual(t,numel(dir(fullfile(folder,'*'))),3); % ., .., original JSON
end

function testSimulationAndMemoryDoNotWrite(t)
    cfg = ConfigManager(struct('simulation',false));
    verifyFalse(t,cfg.persist_rotation_biases());
    folder=tempname; mkdir(folder); cleanup=onCleanup(@() rmdir(folder,'s'));
    path=fullfile(folder,'simulation.json'); write_json(path,struct('simulation',true));
    before=fileread(path); cfg=ConfigManager(path); cfg.rotation_alignment.positive_bias_deg=2;
    verifyFalse(t,cfg.persist_rotation_biases());
    verifyEqual(t,fileread(path),before);
end

function testMalformedLatestFilePreserved(t)
    folder=tempname; mkdir(folder); cleanup=onCleanup(@() rmdir(folder,'s'));
    path=fullfile(folder,'hardware.json'); write_json(path,struct('simulation',false));
    cfg=ConfigManager(path);
    fid=fopen(path,'w'); fprintf(fid,'{invalid'); fclose(fid);
    verifyWarning(t,@() cfg.persist_rotation_biases(),'ConfigManager:RotationBiasSaveFailed');
    verifyEqual(t,fileread(path),'{invalid');
end

function testLatestTightenedBoundPreservesFile(t)
    folder=tempname; mkdir(folder); cleanup=onCleanup(@() rmdir(folder,'s'));
    path=fullfile(folder,'hardware.json'); write_json(path,struct('simulation',false));
    cfg=ConfigManager(path); cfg.rotation_alignment.positive_bias_deg=2;
    write_json(path,struct('simulation',false,'rotation_alignment', ...
        struct('compensation_bound_deg',1,'custom','preserve')));
    before=fileread(path);
    verifyWarning(t,@() cfg.persist_rotation_biases(),'ConfigManager:RotationBiasSaveFailed');
    verifyEqual(t,fileread(path),before);
    verifyEqual(t,numel(dir(fullfile(folder,'*'))),3);
end

function write_json(path,data)
    fid=fopen(path,'w'); cleanup=onCleanup(@() fclose(fid));
    fprintf(fid,'%s',jsonencode(data));
end
