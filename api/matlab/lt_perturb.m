function y = lt_perturb(x, jitter_pct, shimmer_pct, flutter_pct, bw_hz, fs)
    % Band-limited jitter, shimmer, and/or Klatt flutter to a control contour.
    %   jitter_pct  : cycle/fast perturbation depth in percent (default 0)
    %   shimmer_pct : amplitude perturbation depth in percent (default 0)
    %   flutter_pct : Klatt low-frequency flutter depth in percent (default 0)
    %   bw_hz       : lowpass bandwidth for stochastic perturbation in Hz (default 50)
    %   fs          : sampling rate in Hz (default C.fs)
    
    if nargin < 2 || isempty(jitter_pct), jitter_pct = 0.0; end
    if nargin < 3 || isempty(shimmer_pct), shimmer_pct = 0.0; end
    if nargin < 4 || isempty(flutter_pct), flutter_pct = 0.0; end
    if nargin < 5 || isempty(bw_hz), bw_hz = 50.0; end
    if nargin < 6 || isempty(fs), C = lt_constants(); fs = C.fs; end
    
    was_row = isrow(x) && numel(x) > 1;
    if was_row, x = x(:); end
    
    [nb_samples, D] = size(x);
    mod_factor = ones(nb_samples, D);
    
    if flutter_pct ~= 0
        fl = lt_flutter(nb_samples, flutter_pct, [12.7, 7.1, 4.7], 'random', 'klatt', fs);
        mod_factor = mod_factor .* fl;
    end
    
    stoch_pct = hypot(jitter_pct, shimmer_pct);
    if stoch_pct ~= 0
        fopts = struct('type', 'lowpass', 'Wn', bw_hz, 'order', 2);
        for d = 1:D
            nz = lt_colored_noise(nb_samples, 1.0, 'gaussian', fopts, fs);
            nz = nz / max(std(nz), eps);
            mod_factor(:, d) = mod_factor(:, d) .* (1.0 + (stoch_pct / 100.0) * nz);
        end
    end
    
    y = x .* mod_factor;
    if was_row, y = y.'; end
end