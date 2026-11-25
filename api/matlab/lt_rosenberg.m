function f = lt_rosenberg(nb_samples, fo, oq, sq, phase, fs, n0)
    % Polynomial Rosenberg glottal pulse generator (RosenbergGenerator.py).

    if nargin < 3 || isempty(oq), oq = 0.5; end
    if nargin < 4 || isempty(sq), sq = 2.0; end
    if nargin < 5 || isempty(phase), phase = 0.0; end
    if nargin < 6 || isempty(fs), C = lt_constants(); fs = C.fs; end
    if nargin < 7 || isempty(n0), n0 = 0; end
    
    if isa(fo, 'function_handle')
        total_n = n0 + nb_samples;
        t_edges = ((-1:(2 * total_n - 1)).') / (2 * fs);
        f_edges = fo(t_edges);
        if isvector(f_edges), f_edges = f_edges(:); end
        n_ch = size(f_edges, 2);
        trap_pairs = reshape(f_edges(1:end-1, :) + f_edges(2:end, :), 2, total_n, n_ch);
        antideriv = cumsum(reshape(sum(trap_pairs, 1), total_n, n_ch), 1) / (4 * fs);
        antideriv = antideriv((n0 + 1):total_n, :);
    elseif isscalar(fo) || (isrow(fo) && numel(fo) ~= nb_samples && numel(fo) ~= (n0 + nb_samples))
        t = ((n0:(n0 + nb_samples - 1)).') / fs;
        antideriv = t * fo(:).';
    else
        if isvector(fo), fo = fo(:); end
        dt = 1 / fs;
        if n0 > 0 && size(fo, 1) == (n0 + nb_samples)
            antideriv = [zeros(1, size(fo, 2)); cumsum(0.5 * (fo(1:end-1, :) + fo(2:end, :)), 1) * dt];
            antideriv = antideriv((n0 + 1):(n0 + nb_samples), :);
        else
            antideriv = [zeros(1, size(fo, 2)); cumsum(0.5 * (fo(1:end-1, :) + fo(2:end, :)), 1) * dt];
            if n0 > 0
                antideriv = antideriv + fo(1, :) * (n0 / fs);
            end
        end
    end
    
    if ~isscalar(phase) && isvector(phase)
        if numel(phase) == size(antideriv, 1)
            phase = phase(:);
        else
            phase = phase(:).';
        end
    end
    
    phi = mod(antideriv - phase / (2 * pi), 1.0);
    f = zeros(size(phi));
    
    pk = (sq .* oq) ./ (1 + sq);
    tf_open = (phi <= pk) & (pk > 0);
    tf_close = (phi > pk) & (phi <= oq);
    
    if isscalar(pk)
        if pk > 0
            x_open = phi(tf_open) / pk;
            f(tf_open) = 3 * x_open.^2 - 2 * x_open.^3;
        end
    else
        x_open = phi(tf_open) ./ pk(tf_open);
        f(tf_open) = 3 * x_open.^2 - 2 * x_open.^3;
    end
    
    if isscalar(pk) && isscalar(oq)
        if oq > pk
            x_close = (phi(tf_close) - pk) / (oq - pk);
            f(tf_close) = 1 - x_close.^2;
        end
    else
        pk_c = pk; if ~isscalar(pk), pk_c = pk(tf_close); end
        oq_c = oq; if ~isscalar(oq), oq_c = oq(tf_close); end
        x_close = (phi(tf_close) - pk_c) ./ (oq_c - pk_c);
        f(tf_close) = 1 - x_close.^2;
    end
end