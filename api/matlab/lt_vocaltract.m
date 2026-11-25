function vt = lt_vocaltract(areas, nb_samples, atten, min_areas, log_sections, C)
    % Initialize Wave-Reflection Analog (WRA) vocal tract element.
    % areas: 'aa','ii','uu','ae','ih','eh','ah','aw','uh','oo','trach', 1xK vector, or NxK matrix.
    
    if nargin < 3 || isempty(atten), C_def = lt_constants(); atten = C_def.vt_atten; end
    if nargin < 4 || isempty(min_areas), min_areas = 1e-6; end
    if nargin < 5 || isempty(log_sections), log_sections = false; end
    if nargin < 6 || isempty(C), C = lt_constants(); end
    
    if ischar(areas) || isstring(areas)
        areas = lt_get_area(char(areas));
    end
    
    if size(areas, 1) > 1 && size(areas, 2) == 1
        areas = areas.'; % force row vector
    end
    
    K = size(areas, 2);
    if mod(K, 2) ~= 0
        error('Tube must have an even number of cross-sectional areas (got %d).', K);
    end
    
    areas = max(areas, min_areas);
    alpha = 1 - atten ./ sqrt(areas);
    r = (areas(:, 1:end-1) - areas(:, 2:end)) ./ (areas(:, 1:end-1) + areas(:, 2:end));
    
    vt.nb_sections = K;
    vt.ns = K / 2 - 1;
    vt.dz = C.c / (2 * C.fs);
    vt.areas = areas;
    vt.is_dynamic = size(areas, 1) > 1;
    vt.alph_odd = alpha(:, 1:2:end);
    vt.alph_even = alpha(:, 2:2:end);
    vt.r_odd = r(:, 1:2:end);
    vt.r_even = r(:, 2:2:end);
    vt.input_area = areas(:, 1);
    vt.output_area = areas(:, end);
    vt.log_sections = log_sections;
    
    % Internal delay-line state: [f_even (1..ns), b_odd (1..ns)]
    vt.s = zeros(1, 2 * vt.ns);
    if log_sections
        vt.p_sections = zeros(nb_samples, 2, K);
    else
        vt.p_sections = [];
    end
end