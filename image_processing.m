%% image_processing.m 
% Computer Vision image processing class for object detection and analysis

%% functions
classdef image_processing
    methods (Static)
        function [processed_image, images] = process_image(image_background, image, varargin)
            %% Process image: return binary image mask and intermediate images
            images.image_current = image;
            images.image_background = image_background;

            % Default parameters
            diff_threshold = 40;
            smooth_width = 10;
            morph_shape = "disk";

            % Parse optional parameters
            if ~isempty(varargin)
                if isstruct(varargin{1})
                    opts = varargin{1};
                    if isfield(opts, 'diff_threshold') && ~isempty(opts.diff_threshold)
                        diff_threshold = opts.diff_threshold;
                    end
                    if isfield(opts, 'smooth_width') && ~isempty(opts.smooth_width)
                        smooth_width = opts.smooth_width;
                    end
                    if isfield(opts, 'morph_shape') && ~isempty(opts.morph_shape)
                        morph_shape = opts.morph_shape;
                    end
                elseif isnumeric(varargin{1})
                    diff_threshold = varargin{1};
                    if numel(varargin) >= 2 && ~isempty(varargin{2})
                        smooth_width = varargin{2};
                    end
                    if numel(varargin) >= 3 && ~isempty(varargin{3})
                        morph_shape = varargin{3};
                    end
                else
                    p = inputParser;
                    p.KeepUnmatched = true;
                    addParameter(p, 'diff_threshold', diff_threshold, @isnumeric);
                    addParameter(p, 'smooth_width', smooth_width, @isnumeric);
                    addParameter(p, 'morph_shape', morph_shape, @(x) ischar(x) || isstring(x));
                    parse(p, varargin{:});
                    diff_threshold = p.Results.diff_threshold;
                    smooth_width = p.Results.smooth_width;
                    morph_shape = p.Results.morph_shape;
                end
            end

            % image metadata
            [height, width, depth] = size(image);
            [height_b, width_b, depth_b] = size(image_background);

            % verify correct dimensions
            if (height ~= height_b || width ~= width_b || depth ~= depth_b)
                error("Image must match background image dimensions");
            end

            % calculate image subtraction
            image_background_sub = imabsdiff(image_background, image);
            images.image_background_sub = image_background_sub;

            % calculate binary image
            image_binary = any(image_background_sub > diff_threshold, 3);
            images.image_binary = image_binary;

            % morphological operations (reuse SE strel object once)
            SE = strel(char(morph_shape), smooth_width);
            image_erosion = imerode(image_binary, SE);
            images.image_erosion = image_erosion;

            image_dilation = imdilate(image_erosion, SE);
            images.image_dilation = image_dilation;

            % final return image
            processed_image = image_dilation;
        end

        function [object] = calculate_properties(STATS, image)
            %% calculate_properties: calculates x, y, bbox, pixel_idx, and avg rgb value for an object
            % get area
            if isfield(STATS, 'Area')
                object.area = STATS.Area;
            else
                object.area = 0;
            end

            % set x and y centroids
            if isfield(STATS, 'Centroid') && ~isempty(STATS.Centroid)
                object.x = STATS.Centroid(1);
                object.y = STATS.Centroid(2);
            else
                object.x = 0;
                object.y = 0;
            end

            % bounding box: [x, y, width, height]
            if isfield(STATS, 'BoundingBox')
                object.bbox = STATS.BoundingBox;
            else
                object.bbox = [];
            end

            % pixel index list
            if isfield(STATS, 'PixelIdxList')
                object.pixel_idx = STATS.PixelIdxList;
            else
                object.pixel_idx = [];
            end

            % calculate average color
            if isempty(object.pixel_idx)
                object.rgb_mean = [0, 0, 0];
            elseif ndims(image) == 3 && size(image, 3) >= 3
                num_pixels = size(image, 1) * size(image, 2);
                mean_r = mean(double(image(object.pixel_idx)));
                mean_g = mean(double(image(object.pixel_idx + num_pixels)));
                mean_b = mean(double(image(object.pixel_idx + 2 * num_pixels)));
                object.rgb_mean = [mean_r, mean_g, mean_b];
            else
                gray_mean = mean(double(image(object.pixel_idx)));
                object.rgb_mean = [gray_mean, gray_mean, gray_mean];
            end

            % fprintf("X: %.1f Y: %.1f R: %.1f G: %.1f B: %.1f\n", object.x, object.y, object.rgb_mean(1), object.rgb_mean(2), object.rgb_mean(3));
        end

        function [iou] = calculate_iou(obj1, obj2)
            %% calculate_iou: Calculate Intersection over Union between two candidate objects
            % Computes bounding box IoU from [x, y, w, h] and checks pixel indices.
            % Returns max(bbox_iou, pixel_iou).
            iou = 0;
            if isempty(obj1) || isempty(obj2)
                return;
            end

            bbox_iou = 0;
            if isfield(obj1, 'bbox') && isfield(obj2, 'bbox') && ...
               numel(obj1.bbox) >= 4 && numel(obj2.bbox) >= 4
                bbox1 = obj1.bbox;
                bbox2 = obj2.bbox;

                x1_min = bbox1(1);
                y1_min = bbox1(2);
                x1_max = bbox1(1) + bbox1(3);
                y1_max = bbox1(2) + bbox1(4);

                x2_min = bbox2(1);
                y2_min = bbox2(2);
                x2_max = bbox2(1) + bbox2(3);
                y2_max = bbox2(2) + bbox2(4);

                xi_min = max(x1_min, x2_min);
                yi_min = max(y1_min, y2_min);
                xi_max = min(x1_max, x2_max);
                yi_max = min(y1_max, y2_max);

                inter_w = max(0, xi_max - xi_min);
                inter_h = max(0, yi_max - yi_min);
                inter_area = inter_w * inter_h;

                area1 = bbox1(3) * bbox1(4);
                area2 = bbox2(3) * bbox2(4);
                union_area = area1 + area2 - inter_area;

                if union_area > 0
                    bbox_iou = inter_area / union_area;
                end
            end

            pixel_iou = 0;
            if isfield(obj1, 'pixel_idx') && isfield(obj2, 'pixel_idx') && ...
               ~isempty(obj1.pixel_idx) && ~isempty(obj2.pixel_idx)
                inter_count = numel(intersect(obj1.pixel_idx, obj2.pixel_idx));
                if inter_count > 0
                    union_count = numel(union(obj1.pixel_idx, obj2.pixel_idx));
                    if union_count > 0
                        pixel_iou = inter_count / union_count;
                    end
                end
            end

            iou = max(bbox_iou, pixel_iou);
        end

        function [filtered_objects] = deduplicate_objects(objects, iou_threshold)
            %% deduplicate_objects: Suppress overlapping duplicate detections via IoU NMS
            if nargin < 2 || isempty(iou_threshold)
                iou_threshold = 0.25;
            end

            if numel(objects) <= 1
                filtered_objects = objects;
                return;
            end

            % Sort objects descending by area
            areas = [objects.area];
            [~, sort_idx] = sort(areas, 'descend');
            sorted_objects = objects(sort_idx);

            keep_flags = true(size(sorted_objects));
            num_objs = numel(sorted_objects);

            for i = 1:num_objs
                if ~keep_flags(i)
                    continue;
                end
                for j = (i + 1):num_objs
                    if ~keep_flags(j)
                        continue;
                    end
                    iou = image_processing.calculate_iou(sorted_objects(i), sorted_objects(j));
                    if iou > iou_threshold
                        keep_flags(j) = false;
                    end
                end
            end

            filtered_objects = sorted_objects(keep_flags);
        end

        function [min_val, color_quantized] = quantize_object_color(color, available_colors)
            %% quantize_object_color: find closest available color to target color
            % cast to double to prevent uint8 subtraction underflow/saturation
            color_row = reshape(double(color), 1, []);
            subtracted_colors = abs(double(available_colors) - color_row);

            % sum absolute differences across color channels
            sum_rows = sum(subtracted_colors, 2);

            % minimum sum is closest color match
            [min_val, min_idx] = min(sum_rows);

            % return quantized color
            color_quantized = available_colors(min_idx, :);
        end

        function [objects, images] = get_objects_from_image(image_background, image, varargin)
            %% get_objects_from_image: get list of xy, bbox, and rgb mean from objects in image
            iou_threshold = 0.25;
            process_args = {};

            if ~isempty(varargin)
                if isstruct(varargin{1})
                    opts = varargin{1};
                    if isfield(opts, 'iou_threshold') && ~isempty(opts.iou_threshold)
                        iou_threshold = opts.iou_threshold;
                    end
                    process_args = {opts};
                elseif isnumeric(varargin{1}) && isscalar(varargin{1})
                    iou_threshold = varargin{1};
                    process_args = varargin(2:end);
                else
                    p = inputParser;
                    p.KeepUnmatched = true;
                    addParameter(p, 'iou_threshold', 0.25, @isnumeric);
                    parse(p, varargin{:});
                    iou_threshold = p.Results.iou_threshold;
                    unmatched = p.Unmatched;
                    unmatched_fields = fieldnames(unmatched);
                    if ~isempty(unmatched_fields)
                        process_args = cell(1, 2 * numel(unmatched_fields));
                        for k = 1:numel(unmatched_fields)
                            process_args{2*k - 1} = unmatched_fields{k};
                            process_args{2*k} = unmatched.(unmatched_fields{k});
                        end
                    end
                end
            end

            % calculate binary image
            [image_binary, images] = image_processing.process_image(image_background, image, process_args{:});

            % calculate targeted region properties for execution speed
            stats = regionprops(image_binary, 'Area', 'Centroid', 'BoundingBox', 'PixelIdxList');

            % handle case where no objects are detected
            if isempty(stats)
                objects = struct('area', {}, 'x', {}, 'y', {}, 'bbox', {}, 'pixel_idx', {}, 'rgb_mean', {});
                return;
            end

            % iterate through every stat entry and calculate properties
            objects = arrayfun(@(statsEntry) image_processing.calculate_properties(statsEntry, image), stats);

            % deduplicate overlapping candidate regions
            objects = image_processing.deduplicate_objects(objects, iou_threshold);
        end

        function [angle] = calculate_angle(leaf_1, root, leaf_2)
            %% calculate_angle: calculate angle (degrees) between vector (leaf_1 - root) and vector (leaf_2 - root)
            vector_1 = double(leaf_1) - double(root); 
            vector_2 = double(leaf_2) - double(root);

            % calculate dot product and 2D cross determinant
            dot_product = dot(vector_1, vector_2); 
            det_prod = vector_1(1)*vector_2(2) - vector_1(2)*vector_2(1);

            % calculate signed angle in degrees
            angle = atan2d(det_prod, dot_product);
        end
    end
end

%% Read in Original and Background Images

% image = imread('StickersWithNoise.png');
% image_background = imread('NoiseBackground.png');
% 
% % display images
% figure();
% imshow(image);
% title('Original Image');
% figure();
% imshow(image_background);
% title('Background Image');
% 
% % Print overlay
% 
% % get objects
% objects = image_processing.get_objects_from_image(image_background, image);
% 
% % calculate length
% len = size(objects, 1);
% 
% % display image
% figure();
% imshow(image)
% hold on;
% for i = 1:1:len
%     plot(objects(i).x, objects(i).y, 'kO', 'MarkerFaceColor', 'k'); % display centroid
% end
% title('Original Image with Centroid Dots');
