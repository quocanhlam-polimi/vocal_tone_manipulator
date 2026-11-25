function y = lt_interp(nb_samples, t_knots, values, method, fs, n0)
    % Piecewise breakpoint trajectory interpolator (InterpGenerator.py).
    
    if nargin < 4 || isempty(method), method = 'linear'; end
    if nargin < 5 || isempty(fs), C = lt_constants(); fs = C.fs; end
    if nargin < 6 || isempty(n0), n0 = 0; end
    
    t = ((n0:(n0 + nb_samples - 1)).') / fs;
    t_knots = t_knots(:);
    
    if isvector(values) && numel(values) == numel(t_knots)
        values = values(:);
    end
    
    if isscalar(t_knots)
        y = repmat(values(1, :), nb_samples, 1);
        return;
    end
    
    [t_knots, sort_idx] = sort(t_knots);
    values = values(sort_idx, :);
    
    D = size(values, 2);
    y = zeros(nb_samples, D);
    t_clamped = min(max(t, t_knots(1)), t_knots(end));
    
    for d = 1:D
        y(:, d) = interp1(t_knots, values(:, d), t_clamped, method);
    end
end