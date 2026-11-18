function tests = test_cv_tuner_camera
    tests = functiontests(localfunctions);
end

function testStartupUsesExactCameraPixels(testCase)
    startup = rgb_frame(63, 91, [313, 1271, 5041]);
    [camera, ~, calls] = camera_fixture(startup);
    [fig, state] = open_tuner(testCase, camera);

    verifyTrue(testCase, isequal(state.images.image_background, startup), ...
        'Startup background must exactly equal the struct camera frame.');
    verifyEqual(testCase, size(state.images.image_background), [63, 91, 3]);
    verifyClass(testCase, state.images.image_background, 'uint16');
    verifyEqual(testCase, calls(), 1);
    verifyEqual(testCase, displayed_frame(fig, 'Background Reference Frame'), startup);
end

function testLiveCaptureAndReadUseExactCameraPixels(testCase)
    [camera, queue, calls] = camera_fixture(rgb_frame(63, 91, [313, 1271, 5041]));
    [fig, state, stream] = open_tuner(testCase, camera);

    live = rgb_frame(63, 91, [314, 1271, 5041]);
    queue(live);
    stream.TimerFcn(stream, []);
    verifyEqual(testCase, calls(), 2);
    verifyEqual(testCase, displayed_frame(fig, 'Live Camera Stream (Reference Alignment)'), live);

    background = rgb_frame(63, 91, [313, 1272, 5041]);
    queue(background);
    press(fig, 'Capture Background');
    verifyEqual(testCase, calls(), 3);
    verifyEqual(testCase, state.images.image_background, background);
    verifyEqual(testCase, displayed_frame(fig, 'Background Reference Frame'), background);

    current = rgb_frame(63, 91, [313, 1272, 5042]);
    queue(current);
    press(fig, 'Read Image (Run CV Pipeline)');
    verifyEqual(testCase, calls(), 4);
    verifyEqual(testCase, state.images.image_current, current);
    verifyEqual(testCase, displayed_frame(fig, 'Current Frame & Detections (Interactive Overlays)'), current);
end

function testStartupExceptionRetriesSameCamera(testCase)
    observe_camera_drop(testCase);
    [camera, queue, calls] = camera_fixture(disconnection());
    [fig, state, stream] = open_tuner(testCase, camera);

    verify_drop(testCase, 'startup');
    verify_drop(testCase, 'synthetic placeholder');
    verifyEqual(testCase, calls(), 1);
    placeholder = state.images.image_background;
    verifyEqual(testCase, size(placeholder), [480, 640, 3]);
    verifyEqual(testCase, displayed_frame(fig, 'Background Reference Frame'), placeholder);

    recovered = uint8(rgb_frame(480, 640, [7, 97, 187]));
    queue(recovered);
    stream.TimerFcn(stream, []);
    verifyEqual(testCase, calls(), 2);
    verifyEqual(testCase, displayed_frame(fig, 'Live Camera Stream (Reference Alignment)'), recovered);
    verifyEqual(testCase, state.images.image_background, placeholder);

    press(fig, 'Capture Background');
    verifyEqual(testCase, calls(), 3);
    verifyEqual(testCase, state.images.image_background, recovered);
end

function testStartupRejectsInvalidRgb(testCase)
    observe_camera_drop(testCase);
    [camera, ~, calls] = camera_fixture(zeros(63, 91, 'uint8'));
    [~, state] = open_tuner(testCase, camera);

    verify_drop(testCase, 'invalid RGB frame');
    verifyEqual(testCase, calls(), 1);
    verifyEqual(testCase, size(state.images.image_background), [480, 640, 3]);
end

function testInvalidStructInterfacesWarn(testCase)
    observe_camera_drop(testCase);
    cameras = {struct('name', 'missing callback'), struct('snapshot', 5), ...
        repmat(struct('snapshot', @() zeros(2, 2, 3)), 1, 2)};
    for k = 1:numel(cameras)
        lastwarn('');
        [fig, state, stream] = open_tuner(testCase, cameras{k});
        verify_drop(testCase, 'Unsupported camera interface');
        verifyEqual(testCase, size(state.images.image_background), [480, 640, 3]);
        lastwarn('');
        stream.TimerFcn(stream, []);
        verify_drop(testCase, 'Unsupported camera interface');
        close(fig);
    end
end

function testLaterFailuresAndResolutionChangeWarn(testCase)
    observe_camera_drop(testCase);
    startup = uint8(rgb_frame(480, 640, [13, 73, 133]));
    [camera, queue, calls] = camera_fixture(startup);
    [fig, state, stream] = open_tuner(testCase, camera);

    invalid_frames = {[], startup(:,:,1), nan(480, 640, 3), ...
        1i * ones(480, 640, 3), disconnection(), startup(1:end-1,:,:)};
    for k = 1:numel(invalid_frames)
        queue(invalid_frames{k});
        lastwarn('');
        stream.TimerFcn(stream, []);
        verify_drop(testCase, 'stream drop');
        verifyEqual(testCase, calls(), k + 1);
        verifyEqual(testCase, size(displayed_frame(fig, ...
            'Live Camera Stream (Reference Alignment)')), [480, 640, 3]);
        verifyFalse(testCase, isequal(displayed_frame(fig, ...
            'Live Camera Stream (Reference Alignment)'), startup));
    end
    verify_drop(testCase, 'restart the tuner to recalibrate');
    verifyEqual(testCase, state.images.image_background, startup);
end

function testExplicitSyntheticModesDoNotReportCameraDrops(testCase)
    observe_camera_drop(testCase);
    for mode = {'synthetic', 'mock'}
        lastwarn('');
        [fig, state, stream] = open_tuner(testCase, mode{1});
        verify_no_camera_drop(testCase, mode{1}, 'startup');
        stream.TimerFcn(stream, []);
        verify_no_camera_drop(testCase, mode{1}, 'live stream');
        press(fig, 'Capture Background');
        verify_no_camera_drop(testCase, mode{1}, 'Capture Background');
        press(fig, 'Read Image (Run CV Pipeline)');
        verify_no_camera_drop(testCase, mode{1}, 'Read Image');
        verifyEqual(testCase, size(state.images.image_current), [480, 640, 3]);
        verifyNotEmpty(testCase, state.detected_objects);
        close(fig);
    end
end

function [fig, state, stream] = open_tuner(testCase, camera)
    existing_timers = timerfindall;
    [fig, state] = cv_tuner(camera);
    stream = setdiff(timerfindall, existing_timers);
    addTeardown(testCase, @close_tuner, fig, stream);
    stop(stream);
    assertNumElements(testCase, stream, 1);
end

function close_tuner(fig, stream)
    if isvalid(fig), close(fig); end
    stream = stream(isvalid(stream));
    if ~isempty(stream), delete(stream); end
end

function press(fig, label)
    button = findall(fig, 'Type', 'uibutton', 'Text', label);
    button.ButtonPushedFcn(button, []);
end

function frame = displayed_frame(fig, title)
    panel = findall(fig, 'Type', 'uipanel', 'Title', title);
    layer = findall(panel, 'Type', 'image');
    frame = layer.CData;
end

function frame = rgb_frame(rows, cols, channels)
    frame = repmat(reshape(uint16(channels), 1, 1, 3), rows, cols);
end

function [camera, queue, calls] = camera_fixture(first_response)
    response = first_response;
    count = 0;
    camera = struct('snapshot', @capture);
    queue = @set_response;
    calls = @get_count;

    function frame = capture()
        count = count + 1;
        if isa(response, 'MException')
            throw(response);
        end
        frame = response;
    end

    function set_response(next_response)
        response = next_response;
    end

    function value = get_count()
        value = count;
    end
end

function exception = disconnection()
    exception = MException('TunerCameraTest:Disconnected', 'Fixture camera disconnected.');
end

function observe_camera_drop(testCase)
    warning_id = 'cv_tuner:CameraDrop';
    old_setting = warning('query', warning_id);
    [last_message, last_id] = lastwarn;
    addTeardown(testCase, @warning, old_setting);
    addTeardown(testCase, @lastwarn, last_message, last_id);
    warning('on', warning_id);
    lastwarn('');
end

function verify_no_camera_drop(testCase, mode, action)
    [~, warning_id] = lastwarn;
    verifyNotEqual(testCase, warning_id, 'cv_tuner:CameraDrop', ...
        sprintf('Unexpected camera drop for %s during %s.', mode, action));
    lastwarn('');
end

function verify_drop(testCase, detail)
    [message, warning_id] = lastwarn;
    verifyEqual(testCase, warning_id, 'cv_tuner:CameraDrop');
    verifyTrue(testCase, contains(message, detail, 'IgnoreCase', true), message);
end
