classdef BoardAlignmentOverlay < handle
    % Shared image-coordinate reference radius and relative slot markings.
    properties (SetAccess = private)
        Reference
        Notches
        Labels
        Center
        Radius
    end
    properties (Access = private)
        Angles
        LabelRadius
    end
    methods
        function obj = BoardAlignmentOverlay(ax, image_size, geometry)
            obj.Center = [image_size(2), image_size(1)] / 2;
            % Leave room for the outer labels even on small images.
            obj.Radius = min(geometry.board_radius, min(image_size(1:2))/2 - 35);
            obj.Radius = max(1, obj.Radius);
            obj.LabelRadius = obj.Radius + 18;
            obj.Angles = geometry.angles;
            was_held = ishold(ax);
            hold(ax, 'on');
            obj.Reference = plot(ax, nan, nan, 'g--', 'LineWidth', 2, ...
                'Marker', 'o', 'MarkerIndices', 2, 'MarkerSize', 6, ...
                'Tag', 'boardReference', 'HitTest', 'off', 'PickableParts', 'none');
            plot(ax, obj.Center(1), obj.Center(2), 'r+', 'MarkerSize', 10, ...
                'LineWidth', 2, 'Tag', 'boardOrigin', ...
                'HitTest', 'off', 'PickableParts', 'none');
            n = numel(obj.Angles);
            obj.Notches = gobjects(1,n);
            obj.Labels = gobjects(1,n);
            for k = 1:n
                obj.Notches(k) = patch(ax, nan(1,4), nan(1,4), [0.85 0.95 1], ...
                    'FaceAlpha', 0.6, 'EdgeColor', 'none', 'Tag', 'boardSlotNotch', ...
                    'HitTest', 'off', 'PickableParts', 'none');
                obj.Labels(k) = text(ax, 0, 0, sprintf('#%d / %g%s',k,obj.Angles(k),char(176)), ...
                    'Color', [0.85 0.95 1], 'BackgroundColor', [0.1 0.1 0.1], ...
                    'FontSize', 8, 'HorizontalAlignment', 'center', ...
                    'VerticalAlignment', 'middle', 'Margin', 1, 'Tag', 'boardSlotLabel', ...
                    'HitTest', 'off', 'PickableParts', 'none');
            end
            obj.setAngle(geometry.reference_axis_deg);
            if ~was_held, hold(ax,'off'); end
        end

        function setAngle(obj, angle)
            validateattributes(angle, {'numeric'}, {'real','finite','scalar'});
            direction = [cosd(angle), -sind(angle)];
            tip = obj.Center + obj.Radius * direction;
            set(obj.Reference, 'XData', [obj.Center(1),tip(1)], ...
                'YData', [obj.Center(2),tip(2)]);
            for k = 1:numel(obj.Angles)
                theta = obj.Angles(k)-angle;
                radial = [cosd(theta), sind(theta)];
                tangent = [-radial(2), radial(1)];
                center = obj.Center + obj.Radius*radial;
                % First edge is tangent; the notch is a translucent thin strip.
                points = center + [-8;-8;8;8].*tangent + [-1;1;1;-1].*radial;
                % Order the polygon around its perimeter.
                points = points([1 4 3 2],:);
                set(obj.Notches(k),'XData',points(:,1)','YData',points(:,2)');
                label = obj.Center + obj.LabelRadius*radial;
                obj.Labels(k).Position = [label, 0];
            end
        end
    end
end
