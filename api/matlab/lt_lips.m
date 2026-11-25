function lips = lt_lips(output_area, mode, C)
    % Lip radiation and mouth termination model.
    % mode: 'rl' (default Ishizaka-Flanagan RL), 'anechoic' (b = 0), or 'open' (b = -f)
    
    if nargin >= 2 && isstruct(mode)
        C = mode;
        mode = 'rl';
    end
    if nargin < 2 || isempty(mode), mode = 'rl'; end
    if nargin < 3 || isempty(C), C = lt_constants(); end
    
    lips.mode = lower(char(mode));
    lips.area_over_rhoc = output_area / (C.rho_air * C.c);
    lips.is_dynamic = numel(output_area) > 1;
    lips.s = [0.0, 0.0, 0.0]; % [Po_prev, b_prev, f_prev]
    
    switch lips.mode
        case 'rl'
            R = 128.0 / (9.0 * pi^2);
            L = 8.0 * sqrt(output_area / pi) / (3.0 * pi * C.c);
    
            Ldt = 2.0 * C.fs * L;
            a2 = -R - Ldt + R .* Ldt;
            a1 = -R + Ldt - R .* Ldt;
            b2 =  R + Ldt + R .* Ldt;
            b1 = -R + Ldt + R .* Ldt;
    
            lips.c1 = b1 ./ b2;
            lips.c2 = a1 ./ b2;
            lips.c3 = a2 ./ b2;
        case {'anechoic', 'open'}
            lips.c1 = 0.0;
            lips.c2 = 0.0;
            lips.c3 = 0.0;
        otherwise
            error('lt_lips:UnknownMode', 'Unknown lip termination mode: %s', mode);
    end
end