function vf = lt_vf_3mass(nb_samples, opts, C)
    % Self-oscillating 3-mass body-cover model (Titze & Story 2002).
    
    if nargin < 2 || isempty(opts), opts = struct(); end
    if nargin < 3 || isempty(C), C = lt_constants(); end
    
    % Default physiological parameters
    G = 0.2; R = 3.0; H = 0.2;
    sigam = 1050000;
    mub = 5000; muc = 5000;
    rho_tis = C.rho_tis;
    
    act = 0.2; ata = 0.2; alc = 0.5;
    x0_in = [0.011, 0.01];
    zeta = [0.1, 0.6, 0.1];
    Lo = 1.6; To = 0.3;
    Dmo = 0.4; Dlo = 0.2; Dco = 0.2;
    delta = 1e-7;
    
    if isfield(opts, 'act'), act = opts.act; end
    if isfield(opts, 'ata'), ata = opts.ata; end
    if isfield(opts, 'alc'), alc = opts.alc; end
    if isfield(opts, 'x0'), x0_in = opts.x0; end
    if isfield(opts, 'zeta'), zeta = opts.zeta; end
    if isfield(opts, 'Lo'), Lo = opts.Lo; end
    if isfield(opts, 'To'), To = opts.To; end
    if isfield(opts, 'Dmo'), Dmo = opts.Dmo; end
    if isfield(opts, 'Dlo'), Dlo = opts.Dlo; end
    if isfield(opts, 'Dco'), Dco = opts.Dco; end
    if isfield(opts, 'delta'), delta = opts.delta; end
    
    act = expand_col(act, nb_samples);
    ata = expand_col(ata, nb_samples);
    alc = expand_col(alc, nb_samples);
    
    if isvector(x0_in) && numel(x0_in) <= 3
        x0_row = x0_in(:).';
        if numel(x0_row) == 2
            x0_row = [x0_row, 0.0];
        end
        x0 = repmat(x0_row, nb_samples, 1);
    elseif size(x0_in, 2) == 2
        x0 = [x0_in(:, 1:2), zeros(nb_samples, 1)];
    else
        x0 = x0_in(:, 1:3);
    end
    
    if isvector(zeta) && numel(zeta) == 3
        zeta = zeta(:).';
    end
    
    % Geometry rules
    eps = G * (R * act - ata) - H * alc;
    L = Lo .* (1 + eps);
    T = To ./ (1 + 0.8 * eps);
    zn = T .* (1 + ata) / 3;
    Db = (ata .* Dmo + 0.5 * Dlo) ./ (1 + 0.2 * eps);
    Dc = (Dco + 0.5 * Dlo) ./ (1 + 0.2 * eps);
    
    % Nonlinear tissue stress
    ep1 = [-0.5, -0.5, -0.5];
    ep2 = [-0.35, 0.0, -0.05];
    sig0 = [5000, 4000, 10000];
    sig2 = [300000, 13930, 15000];
    Ce = [4.4, 17, 6.5];
    
    strs = zeros(nb_samples, 3);
    for j = 1:3
        strs(:, j) = (-sig0(j) / ep1(j)) * (eps - ep1(j));
        tf = eps > ep2(j);
        if any(tf)
            strs(tf, j) = strs(tf, j) + sig2(j) * (exp(Ce(j) * (eps(tf) - ep2(j))) - 1 - Ce(j) * (eps(tf) - ep2(j)));
        end
    end
    sigmuc = strs(:, 1);
    sigl   = strs(:, 2);
    sigp   = strs(:, 3);
    
    sigm = ata * sigam .* max(0, 1 - 1.07 * (eps - 0.4).^2) + sigp;
    sigb = (0.5 * sigl .* Dlo + sigm .* Dmo) ./ Db;
    sigc = (sigmuc .* Dco + 0.5 * sigl .* Dlo) ./ Dc;
    
    area = L .* T;
    m_cov = rho_tis * area .* Dc;
    k_cov = 2 * muc * area ./ Dc;
    a_nod = zn ./ T;
    b_nod = 1 - a_nod;
    
    k_tot = k_cov + (pi^2 * sigc .* (Dc ./ L)) .* T;
    k1 = k_tot .* a_nod;
    k2 = k_tot .* b_nod;
    Kb = 2 * mub * area ./ Db + pi^2 * sigb .* Db .* T ./ L;
    
    m1 = m_cov .* a_nod;
    m2 = m_cov .* b_nod;
    Mb = rho_tis * area .* Db;
    
    kappa = 0.5 * muc * L .* Dc ./ T;
    kc = (kappa ./ (1/3 - a_nod .* b_nod) - k_cov) .* a_nod .* b_nod;
    
    mmat = [m1, m2, Mb];
    kmat = [k1, k2, Kb];
    bmat = 2 * (zeta .* sqrt(mmat .* kmat));
    
    % 3x3 EoM matrices K_mat(3,3,N), B_mat(3,3,N), w(N,3)
    K_mat = zeros(3, 3, nb_samples);
    B_mat = zeros(3, 3, nb_samples);
    w = 1 ./ mmat;
    
    for i = 1:nb_samples
        K_mat(:, :, i) = [
            -(k1(i) + kc(i)),  kc(i),            k1(i);
             kc(i),           -(k2(i) + kc(i)),  k2(i);
             k1(i),            k2(i),           -(k1(i) + k2(i) + Kb(i))
        ] ./ mmat(i, :).';
    
        B_mat(:, :, i) = [
            -bmat(i, 1),  0,           bmat(i, 1);
             0,          -bmat(i, 2),  bmat(i, 2);
             bmat(i, 1),  bmat(i, 2), -(bmat(i, 1) + bmat(i, 2) + bmat(i, 3))
        ] ./ mmat(i, :).';
    end
    
    vf.type = '3mass';
    vf.length = L;
    vf.thickness = T;
    vf.zn = zn;
    vf.x0 = x0;
    vf.K_mat = K_mat;
    vf.B_mat = B_mat;
    vf.w = w;
    vf.delta = delta;
    vf.c = C.c;
    vf.rho = C.rho_air;
    vf.rhoc = C.rho_air * C.c;
    vf.rhoc2 = C.rho_air * C.c^2;
    vf.dt = 1 / C.fs;
    end
    
    function v = expand_col(x, N)
    if isscalar(x)
        v = repmat(x, N, 1);
    else
        v = x(:);
    end
end