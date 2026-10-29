% Save this as GameState.m
classdef GameState < handle
    properties
        images = struct()
        detected_objects = []
        desired_configuration = []
        available_positions = []
        available_colors = []
    end
end