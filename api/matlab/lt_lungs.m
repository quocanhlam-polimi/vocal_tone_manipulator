function lungs = lt_lungs(nb_samples, lung_pressure, mode, C)
    % Respiratory pressure source and subglottal termination.
    % mode: 'letalker' (0.9*PL - 0.8*blung), 'open' (PL), or 'null' (-0.8*blung)
    
    if nargin < 2 || isempty(lung_pressure), C_def = lt_constants(); lung_pressure = C_def.PL; end
    if nargin < 3 || isempty(mode), mode = 'letalker'; end
    if nargin < 4 || isempty(C), C = lt_constants(); end
    
    lungs.mode = lower(mode);
    if strcmp(lungs.mode, 'null')
        lungs.plung = zeros(nb_samples, 1);
    elseif isscalar(lung_pressure)
        % Default 2 ms raised-cosine onset taper (matches LeTalkerLungs)
        lungs.plung = lt_step(nb_samples, 0.002, [0.0; lung_pressure], 'raised_cos', 0.004 / pi, C.fs);
    else
        lungs.plung = lung_pressure(:);
    end
end