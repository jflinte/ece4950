%% test_image_processing.m
% Verification tests for image_processing static methods

function tests = test_image_processing
    tests = functiontests(localfunctions);
end

function test_dimension_validation(testCase)
    bg = uint8(zeros(100, 100, 3));
    img_diff_h = uint8(zeros(120, 100, 3));
    img_diff_w = uint8(zeros(100, 120, 3));
    img_diff_c = uint8(zeros(100, 100, 1));

    verifyError(testCase, @() image_processing.process_image(bg, img_diff_h), ?MException);
    verifyError(testCase, @() image_processing.process_image(bg, img_diff_w), ?MException);
    verifyError(testCase, @() image_processing.process_image(bg, img_diff_c), ?MException);
end

function test_process_image_outputs_and_options(testCase)
    bg = uint8(zeros(100, 100, 3));
    img = bg;
    img(30:50, 30:50, :) = 200;

    % 2-argument default call
    [proc_img, imgs] = image_processing.process_image(bg, img);
    verifyTrue(testCase, isfield(imgs, 'image_current'));
    verifyTrue(testCase, isfield(imgs, 'image_background'));
    verifyTrue(testCase, isfield(imgs, 'image_background_sub'));
    verifyTrue(testCase, isfield(imgs, 'image_binary'));
    verifyTrue(testCase, isfield(imgs, 'image_erosion'));
    verifyTrue(testCase, isfield(imgs, 'image_dilation'));
    verifyEqual(testCase, proc_img, imgs.image_dilation);

    % Positional parameters
    [proc_pos, ~] = image_processing.process_image(bg, img, 50, 5, 'disk');
    verifyTrue(testCase, islogical(proc_pos));

    % Struct options
    opts.diff_threshold = 30; opts.smooth_width = 8; opts.morph_shape = 'square';
    [proc_struct, ~] = image_processing.process_image(bg, img, opts);
    verifyTrue(testCase, islogical(proc_struct));

    % Name-Value options
    [proc_nv, ~] = image_processing.process_image(bg, img, 'diff_threshold', 30, 'smooth_width', 8);
    verifyTrue(testCase, islogical(proc_nv));
end

function test_calculate_properties(testCase)
    img = uint8(zeros(100, 100, 3));
    img(10:20, 10:20, 1) = 100;
    img(10:20, 10:20, 2) = 150;
    img(10:20, 10:20, 3) = 200;

    stats_mock.Area = 121;
    stats_mock.Centroid = [15, 15];
    stats_mock.BoundingBox = [9.5, 9.5, 11, 11];
    [R, C] = ndgrid(10:20, 10:20);
    stats_mock.PixelIdxList = sub2ind([100, 100], R(:), C(:));

    obj = image_processing.calculate_properties(stats_mock, img);
    verifyEqual(testCase, obj.area, 121);
    verifyEqual(testCase, obj.x, 15);
    verifyEqual(testCase, obj.y, 15);
    verifyEqual(testCase, obj.bbox, [9.5, 9.5, 11, 11]);
    verifyEqual(testCase, size(obj.rgb_mean), [1, 3]);
    verifyEqual(testCase, round(obj.rgb_mean), [100, 150, 200]);

    % Grayscale check
    img_gray = uint8(zeros(100, 100));
    img_gray(10:20, 10:20) = 80;
    obj_gray = image_processing.calculate_properties(stats_mock, img_gray);
    verifyEqual(testCase, size(obj_gray.rgb_mean), [1, 3]);
    verifyEqual(testCase, obj_gray.rgb_mean, [80, 80, 80]);
end

function test_calculate_iou(testCase)
    % Identical bounding boxes
    o1.bbox = [0, 0, 10, 10]; o1.pixel_idx = [];
    o2.bbox = [0, 0, 10, 10]; o2.pixel_idx = [];
    verifyLessThan(testCase, abs(image_processing.calculate_iou(o1, o2) - 1.0), 1e-6);

    % Disjoint bounding boxes
    o3.bbox = [20, 20, 10, 10]; o3.pixel_idx = [];
    verifyEqual(testCase, image_processing.calculate_iou(o1, o3), 0);

    % Overlapping bounding boxes: 5x10 overlap / 150 union = 1/3
    o4.bbox = [5, 0, 10, 10]; o4.pixel_idx = [];
    verifyLessThan(testCase, abs(image_processing.calculate_iou(o1, o4) - (1/3)), 1e-6);

    % Pixel index overlap
    o5.bbox = [100, 100, 1, 1]; o5.pixel_idx = [1; 2; 3; 4];
    o6.bbox = [200, 200, 1, 1]; o6.pixel_idx = [3; 4; 5; 6];
    verifyLessThan(testCase, abs(image_processing.calculate_iou(o5, o6) - (2/6)), 1e-6);
end

function test_deduplicate_objects(testCase)
    cand(1) = struct('area', 500, 'x', 10, 'y', 10, 'bbox', [0, 0, 20, 20], 'pixel_idx', [], 'rgb_mean', [1, 2, 3]);
    cand(2) = struct('area', 300, 'x', 12, 'y', 12, 'bbox', [2, 2, 20, 20], 'pixel_idx', [], 'rgb_mean', [1, 2, 3]);
    cand(3) = struct('area', 450, 'x', 80, 'y', 80, 'bbox', [70, 70, 20, 20], 'pixel_idx', [], 'rgb_mean', [4, 5, 6]);

    deduped = image_processing.deduplicate_objects(cand, 0.25);
    verifyEqual(testCase, numel(deduped), 2);
    verifyEqual(testCase, deduped(1).area, 500);
    verifyEqual(testCase, deduped(2).area, 450);

    verifyEmpty(testCase, image_processing.deduplicate_objects([]));
    verifyEqual(testCase, numel(image_processing.deduplicate_objects(cand(1))), 1);
end

function test_quantize_object_color_uint8(testCase)
    avail = uint8([160, 50, 35; 100, 150, 140; 30, 50, 110]);
    c_test = uint8([150, 40, 30]);
    [min_val, q_col] = image_processing.quantize_object_color(c_test, avail);

    verifyEqual(testCase, q_col, avail(1, :));
    expected_diff = abs(160-150) + abs(50-40) + abs(35-30);
    verifyEqual(testCase, min_val, expected_diff);
end

function test_get_objects_from_image_pipeline(testCase)
    bg = uint8(zeros(100, 100, 3));

    % Empty detection
    [empty_objs, ~] = image_processing.get_objects_from_image(bg, bg);
    verifyEmpty(testCase, empty_objs);
    verifyTrue(testCase, isfield(empty_objs, 'area'));
    verifyTrue(testCase, isfield(empty_objs, 'x'));
    verifyTrue(testCase, isfield(empty_objs, 'y'));
    verifyTrue(testCase, isfield(empty_objs, 'bbox'));
    verifyTrue(testCase, isfield(empty_objs, 'pixel_idx'));
    verifyTrue(testCase, isfield(empty_objs, 'rgb_mean'));

    % Two distinct objects
    img = bg;
    img(20:45, 20:45, :) = 220;
    img(65:90, 65:90, :) = 180;
    [objs, imgs] = image_processing.get_objects_from_image(bg, img);
    verifyEqual(testCase, numel(objs), 2);
    verifyTrue(testCase, isfield(imgs, 'image_dilation'));
end

function test_calculate_angle(testCase)
    ang0 = image_processing.calculate_angle([10, 0], [0, 0], [10, 0]);
    verifyLessThan(testCase, abs(ang0), 1e-6);

    ang90 = image_processing.calculate_angle([10, 0], [0, 0], [0, 10]);
    verifyLessThan(testCase, abs(ang90 - 90), 1e-6);
end
