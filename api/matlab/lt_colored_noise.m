function n = lt_colored_noise(nb_samples, psd_level, dist, filter_opts, fs)
    % White or filtered stationary noise generator (ColoredNoiseGenerator.py).
    % dist: 'uniform' (default,) or 'gaussian'
    %   filter_opts : [] (white), or struct with fields:
    %                   .type    = 'low' | 'high' | 'bandpass' | 'stop' | 'custom'
    %                   .Wn      = cutoff frequency/frequencies in Hz
    %                   .order   = filter order (default 2)
    %                   .b, .a   = custom IIR/FIR coefficients (when .type = 'custom')
    %                   .n_trans = burn-in samples to discard (default 2048)
    %   fs          : sampling rate in Hz (default C.fs)
    
    if nargin < 2 || isempty(psd_level), psd_level = 1.0; end
    if nargin < 3 || isempty(dist), dist = 'uniform'; end
    if nargin < 4, filter_opts = []; end
    if nargin < 5 || isempty(fs), C = lt_constants(); fs = C.fs; end
    
    n_trans = 0;
    has_filter = ~isempty(filter_opts);
    if has_filter
        n_trans = 2048;
        if isfield(filter_opts, 'n_trans'), n_trans = filter_opts.n_trans; end
    end
    
    total_n = nb_samples + n_trans;
    switch lower(dist)
        case 'uniform'
            inno = sqrt(psd_level) * sqrt(12.0) * (rand(total_n, 1) - 0.5);
        case {'gaussian', 'normal'}
            inno = sqrt(psd_level) * randn(total_n, 1);
        otherwise
            error('lt_colored_noise:UnknownDist', 'Unknown distribution: %s', dist);
    end
    
    if ~has_filter
        n = inno;
        return;
    end
    
    ftype = 'low';
    if isfield(filter_opts, 'type'), ftype = lower(char(filter_opts.type)); end
    
    % see matlab butter help
    switch ftype
        case {'low', 'lowpass'}
            butter_type = 'low';
        case {'high', 'highpass'}
            butter_type = 'high';
        case 'bandpass'
            butter_type = 'bandpass';
        case {'stop', 'bandstop'}
            butter_type = 'stop';
        case 'custom'
            butter_type = 'custom';
        otherwise
            error('lt_colored_noise:UnknownFilterType', 'Unknown filter type: %s', ftype);
    end
    
    if strcmp(butter_type, 'custom')
        b = filter_opts.b;
        a = filter_opts.a;
    else
        ord = 2;
        if isfield(filter_opts, 'order'), ord = filter_opts.order; end
        Wn = filter_opts.Wn;
        if exist('butter', 'file')
            [b, a] = butter(ord, Wn / (fs / 2), butter_type);
        else
            % Filter creation if not given
            wc = tan(pi * Wn(1) / fs);
            k1 = sqrt(2) * wc;
            k2 = wc^2;
            norm_c = 1 / (1 + k1 + k2);
            if strcmp(butter_type, 'low')
                b = [k2, 2*k2, k2] * norm_c;
            else
                b = [1, -2, 1] * norm_c;
            end
            a = [1, 2*(k2 - 1)*norm_c, (1 - k1 + k2)*norm_c];
        end
    end
    
    n_full = filter(b, a, inno);
    n = n_full(n_trans + 1:end);
end