function result = washer_algorithm(configFile, verbosity, opts)
% WASHER_ALGORITHM Solves the circular washer rearrangement puzzle.
%
% Syntax:
%   result = washer_algorithm()
%   result = washer_algorithm(configFile)
%   result = washer_algorithm(configFile, verbosity)
%   result = washer_algorithm(configFile, verbosity, opts)
%
% Inputs:
%   configFile - Path to JSON configuration file (default: 'configs/washer_algorithm/config_template.json')
%                or a struct with 'initial_position' and 'final_position'
%   verbosity  - Output level: 'LOW', 'MEDIUM', or 'HIGH' (default: 'MEDIUM')
%   opts       - Optional struct with fields:
%                  reference_washer: char/string to force reference point
%                  magnet_start_degree: numeric (default: 0)
%                  magnet_cost_per_activation: numeric (default: 2)
%
% Outputs:
%   result - Struct containing solve timing, chosen steps, cost breakdowns,
%            and final state.

if nargin < 1 || isempty(configFile)
    configFile = 'configs/washer_algorithm/config_template.json';
end
if nargin < 2 || isempty(verbosity)
    verbosity = 'MEDIUM';
end
if nargin < 3 || isempty(opts)
    opts = struct();
end

verbosity = upper(string(verbosity));
if ~ismember(verbosity, ["LOW", "MEDIUM", "HIGH"])
    error('washer_algorithm:InvalidVerbosity', ...
        'Verbosity must be ''LOW'', ''MEDIUM'', or ''HIGH''.');
end

% Magnet starting position is strictly degree 0
if isfield(opts, 'magnet_start_degree')
    magnet_start_degree = opts.magnet_start_degree;
else
    magnet_start_degree = 0;
end

if isfield(opts, 'magnet_cost_per_activation')
    magnet_cost_per_activation = opts.magnet_cost_per_activation;
else
    magnet_cost_per_activation = 2;
end

% 1. Load & Parse Configuration
[initial_config, final_config, config_name] = parse_config(configFile);

% 2. Start Solve Timer
timerVal = tic;

% Angle order: 0, 60, 120, 180, 240, 300
angles = [0, 60, 120, 180, 240, 300];
N = 6;

current_board = cell(1, N);
final_def_board = cell(1, N);
for i = 1:N
    ang = angles(i);
    current_board{i} = lower(strtrim(initial_config(ang)));
    final_def_board{i} = lower(strtrim(final_config(ang)));
end

if ~isequal(sort(current_board),sort(final_def_board))
    error('washer_algorithm:ColorCountMismatch', ...
        'Initial and final boards must contain the same color counts.');
end

% Magnet initial index (degree 0 corresponds to index 1)
[~, magnet_idx] = min(abs(angles - magnet_start_degree));

% 3. Calculate Reference Alignment Scores
scores = struct();
score_names = cell(1, N);
score_values = zeros(1, N);
for i = 1:N
    item = current_board{i};
    score = compute_reference_score(current_board, final_def_board, item);
    clean_name = regexprep(item, '[^a-zA-Z0-9_]', '_');
    scores.(clean_name) = score;
    score_names{i} = item;
    score_values(i) = score;
end

% Choose Reference Washer
if isfield(opts, 'reference_washer') && ~isempty(opts.reference_washer)
    ref_washer = lower(strtrim(opts.reference_washer));
    if ~isfield(scores, ref_washer)
        error('washer_algorithm:InvalidReference', ...
            'Specified reference washer ''%s'' not found in initial board.', ref_washer);
    end
    ref_score = scores.(ref_washer);
else
    % Default: Maximum score candidate. If tied, prefer 'red' (canonical README reference),
    % otherwise first non-empty candidate.
    max_score = max(score_values);
    best_indices = find(score_values == max_score);
    red_match = find(strcmp(score_names(best_indices), 'red'), 1);
    if ~isempty(red_match)
        chosen_idx = best_indices(red_match);
    else
        chosen_idx = best_indices(1);
        for b = best_indices
            if ~strcmp(score_names{b}, 'empty')
                chosen_idx = b;
                break;
            end
        end
    end
    ref_washer = score_names{chosen_idx};
    ref_score = score_values(chosen_idx);
end

% 4. Build Target Board Aligned to Reference Washer
% Find physical slot of reference washer in initial board
ref_pos_init = find(strcmp(current_board, ref_washer), 1);
[~, ref_pos_final_def] = compute_reference_score(current_board,final_def_board,ref_washer);

target_board = cell(1, N);
for k = 0:(N-1)
    phys_slot = 1 + mod(ref_pos_init - 1 + k, N);
    def_slot = 1 + mod(ref_pos_final_def - 1 + k, N);
    target_board{phys_slot} = final_def_board{def_slot};
end

% Only exact nonempty matches are locked; equal colors are interchangeable.
locked_mask = strcmp(current_board,target_board) & ~strcmp(current_board,'empty');
max_steps = nnz(~locked_mask & ~strcmp(current_board,'empty'));
if max_steps > 0 && ~any(strcmp(current_board,'empty'))
    error('washer_algorithm:NoEmptyBuffer', ...
        'An unsolved board requires an empty buffer slot.');
end

% 5. Iterative Step Execution
steps = struct([]);
step_num = 0;
total_cost = 0;

% Record initial state representation
state_history = {format_circular_state(current_board, ref_pos_init)};

while true
    locked_mask = strcmp(current_board,target_board) & ~strcmp(current_board,'empty');
    prior_locked = locked_mask;
    % Check if all non-empty washers are in target positions
    unsolved_indices = [];
    for i = 1:N
        if ~strcmp(current_board{i}, 'empty') && ~strcmp(current_board{i}, target_board{i})
            unsolved_indices(end+1) = i; %#ok<AGROW>
        end
    end

    if isempty(unsolved_indices)
        break;
    end

    if step_num >= max_steps
        error('washer_algorithm:NoProgress','Planner exceeded its placement bound.');
    end
    step_num = step_num + 1;

    % Evaluate all candidate washers
    candidate_evals = struct([]);
    eval_idx = 0;

    for i = 1:N
        item = current_board{i};
        eval_idx = eval_idx + 1;
        c_entry = struct(...
            'washer', item, ...
            'is_locked', locked_mask(i), ...
            'current_pos', i, ...
            'current_angle', angles(i), ...
            'target_pos', NaN, ...
            'target_angle', NaN, ...
            'status', '', ...
            'empty_final', NaN, ...
            'final_to_empty', NaN, ...
            'start_to_init', NaN, ...
            'init_to_final', NaN, ...
            'magnet_cost', NaN, ...
            'total_cost', Inf, ...
            'note', '');

        if strcmp(item, 'empty')
            c_entry.status = 'Empty space';
            c_entry.note = 'Space not occupied by a washer';
            candidate_evals = [candidate_evals; c_entry]; %#ok<AGROW>
            continue;
        end

        if locked_mask(i)
            if strcmp(item, ref_washer)
                c_entry.status = 'Fixed reference';
                c_entry.note = 'Fixed reference (already in final position)';
            else
                c_entry.status = 'Locked';
                c_entry.note = 'Already in final position';
            end
            candidate_evals = [candidate_evals; c_entry]; %#ok<AGROW>
            continue;
        end

        % Washer needs to be placed into its target position
        eligible_targets = find(strcmp(target_board,item) & ~locked_mask);
        source_entry = c_entry;
        best_entry = c_entry;
        for target_pos = eligible_targets
            c_entry = source_entry;
            c_entry.target_pos = target_pos;
            c_entry.target_angle = angles(target_pos);
            occupant = current_board{target_pos};

            if strcmp(occupant, 'empty')
                % Target position is already empty!
                c_entry.empty_final = 0;
                c_entry.final_to_empty = 0;
                c_entry.start_to_init = circular_dist(magnet_idx, i, N);
                c_entry.init_to_final = circular_dist(i, target_pos, N);
                c_entry.magnet_cost = magnet_cost_per_activation;
                c_entry.total_cost = c_entry.empty_final + c_entry.final_to_empty + ...
                    c_entry.start_to_init + c_entry.init_to_final + ...
                    c_entry.magnet_cost;
                c_entry.status = 'Candidate';
                c_entry.note = sprintf('Final pos (idx %d) is already ''empty''; move idx %d -> %d', ...
                    rel_idx(target_pos, ref_pos_init, N), rel_idx(i, ref_pos_init, N), rel_idx(target_pos, ref_pos_init, N));
            else
                % Target position occupied by occupant washer
                % Find nearest empty position
                empty_slots = find(strcmp(current_board, 'empty'));
                [~, best_e_idx] = min(circular_dist(target_pos, empty_slots, N));
                empty_pos = empty_slots(best_e_idx);

                c_entry.empty_final = circular_dist(magnet_idx, target_pos, N);
                c_entry.final_to_empty = circular_dist(target_pos, empty_pos, N);
                c_entry.start_to_init = circular_dist(empty_pos, i, N);
                c_entry.init_to_final = circular_dist(i, target_pos, N);
                c_entry.magnet_cost = 2 * magnet_cost_per_activation;
                c_entry.total_cost = c_entry.empty_final + c_entry.final_to_empty + ...
                    c_entry.start_to_init + c_entry.init_to_final + ...
                    c_entry.magnet_cost;
                c_entry.status = 'Candidate';
                c_entry.note = sprintf('Final pos (idx %d) has ''%s''; move ''%s'' %d -> %d, then ''%s'' %d -> %d', ...
                    rel_idx(target_pos, ref_pos_init, N), occupant, occupant, ...
                    rel_idx(target_pos, ref_pos_init, N), rel_idx(empty_pos, ref_pos_init, N), ...
                    item, rel_idx(i, ref_pos_init, N), rel_idx(target_pos, ref_pos_init, N));
            end

            % Apply the established cost/tie order to targets of this source.
            if c_entry.total_cost < best_entry.total_cost || ...
                    (c_entry.total_cost == best_entry.total_cost && ...
                     ((c_entry.empty_final == 0 && best_entry.empty_final > 0) || ...
                      (c_entry.empty_final == best_entry.empty_final && ...
                       c_entry.start_to_init < best_entry.start_to_init)))
                best_entry = c_entry;
            end
        end
        candidate_evals = [candidate_evals; best_entry]; %#ok<AGROW>
    end

    % Select candidate with minimum total cost
    valid_indices = find([candidate_evals.total_cost] < Inf);
    if isempty(valid_indices)
        error('washer_algorithm:NoValidMoves', 'No valid moves found to progress.');
    end

    % Multi-tier tie breaking:
    % 1. total_cost (min)
    % 2. direct move into already empty final pos (empty_final == 0)
    % 3. start_to_init (min empty arm traverse)
    best_idx = valid_indices(1);
    for vi = valid_indices
        curr_c = candidate_evals(vi);
        best_c = candidate_evals(best_idx);
        if curr_c.total_cost < best_c.total_cost
            best_idx = vi;
        elseif curr_c.total_cost == best_c.total_cost
            if curr_c.empty_final == 0 && best_c.empty_final > 0
                best_idx = vi;
            elseif curr_c.empty_final == best_c.empty_final
                if curr_c.start_to_init < best_c.start_to_init
                    best_idx = vi;
                end
            end
        end
    end
    chosen_candidate_idx = best_idx;
    chosen = candidate_evals(chosen_candidate_idx);

    % Execute chosen step
    step_record = struct();
    step_record.step_number = step_num;
    step_record.chosen_washer = chosen.washer;
    step_record.cost_breakdown = chosen;
    step_record.candidate_evaluations = candidate_evals;
    step_record.sub_moves = {};

    target_pos = chosen.target_pos;
    occupant = current_board{target_pos};

    if strcmp(occupant, 'empty')
        % Single washer move
        init_pos = chosen.current_pos;
        current_board{init_pos} = 'empty';
        current_board{target_pos} = chosen.washer;
        magnet_idx = target_pos;

        sub_move = sprintf("Move '%s' from idx %d (%d°) to idx %d (%d°)", ...
            chosen.washer, rel_idx(init_pos, ref_pos_init, N), angles(init_pos), ...
            rel_idx(target_pos, ref_pos_init, N), angles(target_pos));
        step_record.sub_moves{end+1} = sub_move;
        state_history{end+1} = format_circular_state(current_board, ref_pos_init); %#ok<AGROW>
    else
        % Evacuate occupant first, then move chosen washer
        empty_slots = find(strcmp(current_board, 'empty'));
        [~, best_e_idx] = min(circular_dist(target_pos, empty_slots, N));
        empty_pos = empty_slots(best_e_idx);

        % Sub-move 1: occupant -> empty
        current_board{empty_pos} = occupant;
        current_board{target_pos} = 'empty';
        sub_move1 = sprintf("Move '%s' from idx %d (%d°) to empty idx %d (%d°)", ...
            occupant, rel_idx(target_pos, ref_pos_init, N), angles(target_pos), ...
            rel_idx(empty_pos, ref_pos_init, N), angles(empty_pos));
        step_record.sub_moves{end+1} = sub_move1;
        state_history{end+1} = format_circular_state(current_board, ref_pos_init); %#ok<AGROW>

        % Sub-move 2: chosen washer -> target
        init_pos = chosen.current_pos;
        current_board{init_pos} = 'empty';
        current_board{target_pos} = chosen.washer;
        magnet_idx = target_pos;
        sub_move2 = sprintf("Move '%s' from idx %d (%d°) to target idx %d (%d°)", ...
            chosen.washer, rel_idx(init_pos, ref_pos_init, N), angles(init_pos), ...
            rel_idx(target_pos, ref_pos_init, N), angles(target_pos));
        step_record.sub_moves{end+1} = sub_move2;
        state_history{end+1} = format_circular_state(current_board, ref_pos_init); %#ok<AGROW>
    end

    % Each macro preserves established placements and adds at least one.
    locked_mask = strcmp(current_board,target_board) & ~strcmp(current_board,'empty');
    if ~all(locked_mask(prior_locked)) || nnz(locked_mask) <= nnz(prior_locked) || ...
            ~isequal(sort(current_board),sort(final_def_board))
        error('washer_algorithm:NoProgress', ...
            'A macro must preserve placements and multiplicity and place a washer.');
    end

    total_cost = total_cost + chosen.total_cost;
    step_record.state_after = format_circular_state(current_board, ref_pos_init);
    step_record.magnet_pos_after = angles(magnet_idx);
    steps = [steps; step_record]; %#ok<AGROW>
end

solve_time_seconds = toc(timerVal);

% 6. Populate Return Struct
result = struct();
result.config_file = config_name;
result.verbosity = char(verbosity);
result.solve_time_seconds = solve_time_seconds;
result.solve_time_ms = solve_time_seconds * 1000;
result.reference_washer = ref_washer;
result.reference_score = ref_score;
result.all_scores = scores;
result.angles = angles;
result.initial_board = initial_config;
result.target_board = target_board;
result.final_board = current_board;
result.steps = steps;
result.state_history = state_history;
result.total_steps = length(steps);
result.total_cost = total_cost;
result.is_solved = is_puzzle_solved(current_board, target_board);

% 7. Display Console Output according to Verbosity
display_results(result, verbosity);
end

%% ================= Helper Functions =================

function [initial_config, final_config, config_name] = parse_config(configFile)
if ischar(configFile) || isstring(configFile)
    config_name = char(configFile);
    resolved_path = config_name;
    if ~exist(resolved_path, 'file')
        cand_path = fullfile('configs', 'washer_algorithm', config_name);
        if exist(cand_path, 'file')
            resolved_path = cand_path;
        else
            error('washer_algorithm:FileNotFound', 'Config file ''%s'' not found.', config_name);
        end
    end
    raw = fileread(resolved_path);
    data = jsondecode(raw);
elseif isstruct(configFile)
    config_name = 'in-memory-struct';
    data = configFile;
else
    error('washer_algorithm:InvalidConfig', 'Config must be a file path or struct.');
end

if ~isfield(data, 'initial_position') || ~isfield(data, 'final_position')
    error('washer_algorithm:InvalidConfigFormat', ...
        'Config must contain ''initial_position'' and ''final_position''.');
end

initial_config = struct_to_angle_containers(data.initial_position);
final_config = struct_to_angle_containers(data.final_position);
end

function map = struct_to_angle_containers(s)
map = containers.Map('KeyType', 'double', 'ValueType', 'char');
fn = fieldnames(s);
for i = 1:length(fn)
    k_str = fn{i};
    num_str = regexprep(k_str, '[^0-9]', '');
    ang = str2double(num_str);
    val = s.(k_str);
    map(ang) = char(val);
end
end

function [score, idx_final] = compute_reference_score(init_board, final_def_board, candidate_item)
N = length(init_board);
idx_init = find(strcmp(init_board,candidate_item),1);
final_indices = find(strcmp(final_def_board,candidate_item));
score = 0;
idx_final = [];
if isempty(idx_init) || isempty(final_indices)
    return;
end
idx_final = final_indices(1);
% Keep the first physical occurrence on score ties, matching unique colors.
for candidate_final = final_indices
    matches = 0;
    for k = 0:(N-1)
        i_idx = 1 + mod(idx_init - 1 + k,N);
        f_idx = 1 + mod(candidate_final - 1 + k,N);
        if strcmp(init_board{i_idx},final_def_board{f_idx})
            matches = matches + 1;
        end
    end
    if matches > score
        score = matches;
        idx_final = candidate_final;
    end
end
end

function d = circular_dist(i, j, N)
d = min(abs(i - j), N - abs(i - j));
end

function r = rel_idx(phys_idx, ref_phys_idx, N)
% 1-based index relative to reference washer:
% ref washer is at relative index 1
r = 1 + mod(phys_idx - ref_phys_idx, N);
end

function str = format_circular_state(board, ref_idx)
N = length(board);
% In README convention:
% Starting from item immediately preceding ref_idx (index 6 relative to ref):
% e.g. black -> red -> blue -> green -> empty -> yellow
ordered = cell(1, N);
for k = 1:N
    % Offset so that item at relative index 6 (k=1) comes first, followed by ref (k=2)
    idx = 1 + mod(ref_idx - 1 + (k - 2), N);
    ordered{k} = board{idx};
end
str = strjoin(ordered, '->');
end

function solved = is_puzzle_solved(current_board, target_board)
N = length(current_board);
solved = true;
for i = 1:N
    if ~strcmp(current_board{i}, target_board{i})
        solved = false;
        return;
    end
end
end

function display_results(result, verbosity)
fprintf('\n============================================================\n');
fprintf('  WASHER PUZZLE SOLVER REPORT [%s VERBOSITY]\n', char(verbosity));
fprintf('============================================================\n');
fprintf('Configuration File : %s\n', result.config_file);
fprintf('Solve Execution Time: %.4f ms (%.6f s)\n', result.solve_time_ms, result.solve_time_seconds);
fprintf('Reference Washer   : %s (Baseline Match Score: %d / 6)\n', ...
    result.reference_washer, result.reference_score);
fprintf('Total Steps Executed: %d\n', result.total_steps);
fprintf('Total Move Cost    : %d\n', result.total_cost);
if result.is_solved
    fprintf('Solve Status       : SUCCESS (Target reached)\n');
else
    fprintf('Solve Status       : INCOMPLETE\n');
end

if verbosity == "LOW"
    fprintf('============================================================\n\n');
    return;
end

% MEDIUM and HIGH verbosity: Show chosen steps
if verbosity == "HIGH"
    fprintf('\n--- Reference Alignment Scores ---\n');
    fn = fieldnames(result.all_scores);
    for i = 1:length(fn)
        fprintf('  %-10s : %d matches\n', fn{i}, result.all_scores.(fn{i}));
    end
end

fprintf('\n--- Executed Step Details ---\n');
fprintf('Initial State (rel): %s\n', result.state_history{1});

for s = 1:length(result.steps)
    step = result.steps(s);
    fprintf('\n>>> STEP %d: Chosen Washer = %s (Step Cost = %d)\n', ...
        step.step_number, upper(step.chosen_washer), step.cost_breakdown.total_cost);

    % If HIGH verbosity, show full candidate evaluation table matching README Table 1
    if verbosity == "HIGH"
        fprintf('  Candidate Comparison Table for Step %d:\n', step.step_number);
        fprintf('  | %-10s | %-12s | %-14s | %-19s | %-13s | %-15s | %-10s | %s\n', ...
            'Washer', 'Empty Final', 'Final to Empty', 'Empty/Start to Init', ...
            'Init to Final', 'Magnet Use Cost', 'Total Cost', 'Notes');
        fprintf('  | %s | %s | %s | %s | %s | %s | %s | %s\n', ...
            repmat('-', 1, 10), repmat('-', 1, 12), repmat('-', 1, 14), ...
            repmat('-', 1, 19), repmat('-', 1, 13), repmat('-', 1, 15), ...
            repmat('-', 1, 10), repmat('-', 1, 35));

        c_evals = step.candidate_evaluations;
        for c = 1:length(c_evals)
            item = c_evals(c);
            if isnan(item.empty_final)
                ef_str = '—';
                fe_str = '—';
                si_str = '—';
                if_str = '—';
                mg_str = '—';
                tc_str = '—';
            else
                ef_str = sprintf('%d', item.empty_final);
                fe_str = sprintf('%d', item.final_to_empty);
                si_str = sprintf('%d', item.start_to_init);
                if_str = sprintf('%d', item.init_to_final);
                mg_str = sprintf('%d', item.magnet_cost);
                tc_str = sprintf('%d', item.total_cost);
            end
            is_selected = strcmp(item.washer, step.chosen_washer);
            if is_selected
                tag = ' [SELECTED]';
            else
                tag = '';
            end
            fprintf('  | %-10s | %-12s | %-14s | %-19s | %-13s | %-15s | %-10s | %s%s\n', ...
                upper(item.washer), ef_str, fe_str, si_str, if_str, mg_str, tc_str, item.note, tag);
        end
        fprintf('\n');
    end

    % Show Cost Breakdown of the chosen move
    cb = step.cost_breakdown;
    fprintf('  Cost Breakdown:\n');
    fprintf('    Empty Final Position (Start -> Final) : %d\n', cb.empty_final);
    fprintf('    Final to Empty                        : %d\n', cb.final_to_empty);
    fprintf('    Empty/Start to Init                   : %d\n', cb.start_to_init);
    fprintf('    Init to Final                         : %d\n', cb.init_to_final);
    fprintf('    Magnet Use Cost                       : %d\n', cb.magnet_cost);
    fprintf('    -------------------------------------------\n');
    fprintf('    Total Step Cost                       : %d\n', cb.total_cost);

    % Show sub-moves executed
    for sm = 1:length(step.sub_moves)
        fprintf('    * %s\n', step.sub_moves{sm});
    end
    fprintf('  State after step: %s\n', step.state_after);
end

fprintf('\n--- Intermediate State Progression ---\n');
for h = 1:length(result.state_history)
    fprintf('  %d. %s\n', h, result.state_history{h});
end
fprintf('============================================================\n\n');
end
