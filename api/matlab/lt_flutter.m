function y = lt_flutter(nb_samples, depth, freqs, phases, mode, fs, n0)
    % Klatt sum-of-sinusoids low-frequency flutter/tremor generator.
    % mode: 'additive' (default), 'multiplicative', or 'klatt'
    
    if nargin < 2 || isempty(depth), depth = 0.5; end
    if nargin < 3 || isempty(freqs), freqs = [12.7, 7.1, 4.7]; end
    if nargin < 4 || isempty(phases), phases = 'random'; end
    if nargin < 5 || isempty(mode), mode = 'additive'; end
    if nargin < 6 || isempty(fs), C = lt_constants(); fs = C.fs; end
    if nargin < 7 || isempty(n0), n0 = 0; end
    
    freqs = freqs(:).';
    M = numel(freqs);
    t = ((n0:(n0 + nb_samples - 1)).') / fs;
    
    if (ischar(phases) || (isstring(phases) && isscalar(phases))) && strcmpi(char(phases), 'random')
        phases = 2 * pi * rand(1, M);
    else
        phases = phases(:).';
        if isscalar(phases)
            phases = repmat(phases, 1, M);
        end
    end
    
    osc = sum(sin(2 * pi * (t * freqs) + phases), 2) / M;
    
    switch lower(mode)
        case 'additive'
            y = depth * osc;
        case 'multiplicative'
            y = 1.0 + depth * osc;
        case 'klatt'
            % Depth specified in percent (e.g., depth = 1.0 -> +/- 1% modulation)
            y = 1.0 + (depth / 100.0) * osc;
        otherwise
            error('lt_flutter:UnknownMode', 'Unknown flutter mode: %s', mode);
    end
end