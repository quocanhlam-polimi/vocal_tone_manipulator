function [x, phi] = lt_sine(nb_samples, fo, phi0, analytic, fs, n0)
    % (SineGenerator.py)
    % fo can be:
    %   - scalar or 1 x C row vector (constant frequency in Hz)
    %   - nb_samples x C array (instantaneous frequency starting at n0)
    %   - (n0 + nb_samples) x C array (full frequency trajectory from sample 0)
    %   - function handle @(t) returning frequency in Hz
    
    if nargin < 3 || isempty(phi0), phi0 = 0.0; end
    if nargin < 4 || isempty(analytic), analytic = false; end
    if nargin < 5 || isempty(fs), C = lt_constants(); fs = C.fs; end
    if nargin < 6 || isempty(n0), n0 = 0; end
    
    t = ((n0:(n0 + nb_samples - 1)).') / fs;
    
    if isa(fo, 'function_handle')
        % 2x-upsampled half-sample-edge trapezoidal integration (matches _functions.trapezoid_rule)
        total_n = n0 + nb_samples;
        t_edges = ((-1:(2 * total_n - 1)).') / (2 * fs);
        f_edges = fo(t_edges);
        if isvector(f_edges), f_edges = f_edges(:); end
        n_ch = size(f_edges, 2);
        trap_pairs = reshape(f_edges(1:end-1, :) + f_edges(2:end, :), 2, total_n, n_ch);
        phase_cycles = cumsum(reshape(sum(trap_pairs, 1), total_n, n_ch), 1) / (4 * fs);
        phase_cycles = phase_cycles((n0 + 1):total_n, :);
        phi = 2 * pi * phase_cycles;
    elseif isscalar(fo) || (isrow(fo) && numel(fo) ~= nb_samples && numel(fo) ~= (n0 + nb_samples))
        phi = 2 * pi * (t * fo(:).');
    else
        if isvector(fo), fo = fo(:); end
        dt = 1 / fs;
        if n0 > 0 && size(fo, 1) == (n0 + nb_samples)
            phase_cycles = [zeros(1, size(fo, 2)); cumsum(0.5 * (fo(1:end-1, :) + fo(2:end, :)), 1) * dt];
            phase_cycles = phase_cycles((n0 + 1):(n0 + nb_samples), :);
        else
            phase_cycles = [zeros(1, size(fo, 2)); cumsum(0.5 * (fo(1:end-1, :) + fo(2:end, :)), 1) * dt];
            if n0 > 0
                phase_cycles = phase_cycles + fo(1, :) * (n0 / fs);
            end
        end
        phi = 2 * pi * phase_cycles;
    end
    
    if (ischar(phi0) || (isstring(phi0) && isscalar(phi0))) && strcmpi(char(phi0), 'random')
        phi0 = 2 * pi * rand(1, size(phi, 2));
    elseif ~isscalar(phi0) && isvector(phi0)
        if numel(phi0) == size(phi, 1)
            phi0 = phi0(:);
        else
            phi0 = phi0(:).';
        end
    end
    
    phi = phi + phi0;
    
    if analytic
        x = exp(1i * (phi - pi / 2));
    else
        x = sin(phi);
    end
end