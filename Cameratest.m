

%% WebCam Setup
vid = [];

try
    if ismac
        adaptor = 'macvideo';
        vid = videoinput(adaptor, 'Brio 100');
    elseif ispc
        adaptor = 'winvideo';
        resolution = 'MJPG_640x480';
        vid = videoinput(adaptor, 'Brio 100', resolution);
    else
        error('Unsupported platform.');
    end



    set(vid, 'TriggerRepeat', Inf);
    vid.FrameGrabInterval = 1;

    start(vid);
    preview(vid);

    pause(2);
    flushdata(vid);
    dataBg = getdata(vid, 1);
    bgImg = dataBg(:,:,1);

    gameState.images.background = bgImg;
    disp("Got Background")

    pause(10);
    flushdata(vid);
    dataCurrent = getdata(vid, 1);
    currentImg = dataCurrent(:,:,1);

    gameState.images.current = currentImg;
    disp("Got Current")
    pause(2);

    gameState.images.diff = imabsdiff(gameState.images.current, gameState.images.background);

    stop(vid);
    delete(vid);
    clear vid;

catch ME
    if ~isempty(vid) && isvalid(vid)
        try
            stop(vid);
        catch
        end
        delete(vid);
        clear vid;
    end
    rethrow(ME)
end

figure;
subplot(1,3,1); imshow(gameState.images.background); title('Background');
subplot(1,3,2); imshow(gameState.images.current); title('Current');
subplot(1,3,3); imshow(gameState.images.diff); title('Difference');
clear vid;

%display images
figure;
subplot(1,3,1); imshow(gameState.images.background); title('Background');
subplot(1,3,2); imshow(gameState.images.current); title('Current');
subplot(1,3,3); imshow(gameState.images.diff); title('Difference');