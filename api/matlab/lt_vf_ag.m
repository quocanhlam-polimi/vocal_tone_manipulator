function vf = lt_vf_ag(ag, length_cm, C)
    % Prescribed glottal area vocal fold model (VocalFoldsAg).
    
    if nargin < 3 || isempty(C), C = lt_constants(); end
    if nargin < 2 || isempty(length_cm), length_cm = C.male_vf_params.L0; end
    
    ag = ag(:);
    if isscalar(length_cm)
        length_cm = repmat(length_cm, numel(ag), 1);
    else
        length_cm = length_cm(:);
    end
    
    vf.type = 'ag';
    vf.ag = ag;
    vf.length = length_cm;
    vf.c = C.c;
    vf.rho = C.rho_air;
    vf.rhoc2 = C.rho_air * C.c^2;
end