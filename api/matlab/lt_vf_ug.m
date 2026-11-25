function vf = lt_vf_ug(ug, length_cm, C)
    % Prescribed glottal volume velocity source model (VocalFoldsUg).
    
    if nargin < 3 || isempty(C), C = lt_constants(); end
    if nargin < 2 || isempty(length_cm), length_cm = C.male_vf_params.L0; end
    
    ug = ug(:);
    if isscalar(length_cm)
        length_cm = repmat(length_cm, numel(ug), 1);
    else
        length_cm = length_cm(:);
    end
    
    vf.type = 'ug';
    vf.ug_prescribed = ug;
    vf.length = length_cm;
    vf.c = C.c;
    vf.rho = C.rho_air;
end