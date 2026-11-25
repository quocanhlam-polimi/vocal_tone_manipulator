function [areas_out, L_cm] = lt_resample_area(areas, target, target_type, method, C)
    % Spatially resample a cross-sectional area vector/matrix to an even section count.
    %   target_type : 'sections' (default) or 'length'
    %   method      : interpolation method ('pchip' default, 'linear', 'spline')
    
    if nargin < 3 || isempty(target_type), target_type = 'sections'; end
    if nargin < 4 || isempty(method), method = 'pchip'; end
    if nargin < 5 || isempty(C), C = lt_constants(); end
    
    if ischar(areas) || isstring(areas)
        areas = lt_get_area(char(areas));
    end
    if iscolumn(areas)
        areas = areas.';
    end
    
    dz = C.c / (2 * C.fs);
    switch lower(target_type)
        case 'sections'
            K_new = round(target);
            if mod(K_new, 2) ~= 0
                error('lt_resample_area:OddSections', 'Target section count must be even (got %d).', K_new);
            end
        case 'length'
            K_new = max(2, 2 * round((target / dz) / 2));
        otherwise
            error('lt_resample_area:UnknownTargetType', 'target_type must be ''sections'' or ''length''.');
    end
    
    [N, K_old] = size(areas);
    x_old = linspace(0, 1, K_old);
    x_new = linspace(0, 1, K_new);
    
    areas_out = zeros(N, K_new);
    for i = 1:N
        areas_out(i, :) = max(1e-6, interp1(x_old, areas(i, :), x_new, method));
    end
    L_cm = K_new * dz;
end