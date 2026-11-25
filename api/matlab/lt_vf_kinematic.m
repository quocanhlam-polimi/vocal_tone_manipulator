function vf = lt_vf_kinematic(nb_samples, fo, opts, C)
    % Kinematic ribbon vocal fold model (Titze 1984 / 1989) (KinematicVocalFolds.py).
    
    if nargin < 3 || isempty(opts), opts = struct(); end
    if nargin < 4 || isempty(C), C = lt_constants(); end
    
    L0 = C.male_vf_params.L0;
    T0 = C.male_vf_params.T0;
    xim = C.male_vf_params.xim;
    fo2L = C.male_vf_params.fo2L;
    Qa = C.kinematic_params.Qa;
    Qs = C.kinematic_params.Qs;
    Qb = []; % Linear z-profile by default
    Qp = C.kinematic_params.Qp;
    Qnp = C.kinematic_params.Qnp;
    phi0 = 0.0;
    Ny = 21;
    Nz = 15;
    asymmetric = false;
    
    if isfield(opts, 'L0'), L0 = opts.L0; end
    if isfield(opts, 'T0'), T0 = opts.T0; end
    if isfield(opts, 'xim'), xim = opts.xim; end
    if isfield(opts, 'fo2L'), fo2L = opts.fo2L; end
    if isfield(opts, 'Qa'), Qa = opts.Qa; end
    if isfield(opts, 'Qs'), Qs = opts.Qs; end
    if isfield(opts, 'Qb'), Qb = opts.Qb; end
    if isfield(opts, 'Qp'), Qp = opts.Qp; end
    if isfield(opts, 'Qnp'), Qnp = opts.Qnp; end
    if isfield(opts, 'phi0'), phi0 = opts.phi0; end
    if isfield(opts, 'Ny'), Ny = opts.Ny; end
    if isfield(opts, 'Nz'), Nz = opts.Nz; end
    if isfield(opts, 'asymmetric'), asymmetric = logical(opts.asymmetric); end
    
    % Asymmetric mode if any parameter has 2 [left, right] columns
    if ~asymmetric
        lr_candidates = {xim, Qa, Qs, Qb, Qp, Qnp, phi0};
        for c = 1:numel(lr_candidates)
            v = lr_candidates{c};
            if ~isempty(v) && ~ischar(v) && ~isstring(v) && size(v, 2) == 2
                asymmetric = true;
                break;
            end
        end
        if ~isa(fo, 'function_handle') && ~isscalar(fo) && size(fo, 2) == 2
            asymmetric = true;
        end
    end
    
    
    [xi_ref, phi] = lt_sine(nb_samples, fo, phi0, true, C.fs);
    if isa(fo, 'function_handle')
        t_vec = ((0:(nb_samples - 1)).') / C.fs;
        fo_val = fo(t_vec);
    else
        fo_val = fo;
    end
    if isvector(fo_val), fo_val = fo_val(:); end
    fo_mean = mean(fo_val, 2);
    
    if isa(fo2L, 'function_handle')
        L = fo2L(fo_mean, L0);
    elseif (ischar(fo2L) || (isstring(fo2L) && isscalar(fo2L))) && strcmpi(char(fo2L), 'letalker')
        L = 0.56 * L0 .* sqrt(fo_mean / 125.0);
    else
        if ischar(fo2L) || (isstring(fo2L) && isscalar(fo2L))
            fo2L = C.male_vf_params.fo2L;
        end
        L = fo_to_L_titze(fo_mean, L0, fo2L(1), fo2L(2), C.rho_tis);
    end
    L = expand_to_n(L, nb_samples);
    eps_strain = L / L0 - 1;
    T = T0 ./ (1 + 0.8 * eps_strain);
    
    y = linspace(0, 1, Ny);     % 0 = anterior, 1 = posterior
    z = linspace(0, 1, Nz);     % 0 = inferior, 1 = superior
    Y0 = linspace(1, 0, Ny).';
    Y1 = reshape(sin(pi * y), 1, Ny, 1);
    
    if ~asymmetric
        % Symmetric folds
        xi0_in = [];
        if isfield(opts, 'xi0'), xi0_in = opts.xi0; end
        xi0 = compute_xi0_side(nb_samples, Ny, Nz, Y0, z, xim, Qa, Qs, Qb, xi0_in);
    
        Z1 = exp(-1i * 2 * pi * reshape(Qp, [], 1, 1) .* (reshape(z, 1, 1, Nz) - reshape(Qnp, [], 1, 1)));
        xim_v = reshape(xim, [], 1, 1);
        xi_ref_v = reshape(xi_ref(:, 1), nb_samples, 1, 1);
    
        xi1 = real(xi_ref_v .* Z1 .* Y1) .* xim_v;
        xi = max(0, xi0 + xi1);
    
        w = 2 * min(xi, [], 3);
        tf_contact = double((xi0 + xi1) <= 0);
    else
        % Asymmetric folds
        xim_lr = expand_lr(xim, nb_samples);
        Qa_lr  = expand_lr(Qa, nb_samples);
        Qs_lr  = expand_lr(Qs, nb_samples);
        Qp_lr  = expand_lr(Qp, nb_samples);
        Qnp_lr = expand_lr(Qnp, nb_samples);
        if isempty(Qb)
            Qb_lr = {[], []};
        else
            Qb_mat = expand_lr(Qb, nb_samples);
            Qb_lr = {Qb_mat(:, 1), Qb_mat(:, 2)};
        end
    
        if size(xi_ref, 2) == 1
            xi_ref = [xi_ref, xi_ref];
        end
    
        xi0_L = compute_xi0_side(nb_samples, Ny, Nz, Y0, z, xim_lr(:, 1), Qa_lr(:, 1), Qs_lr(:, 1), Qb_lr{1}, []);
        xi0_R = compute_xi0_side(nb_samples, Ny, Nz, Y0, z, xim_lr(:, 2), Qa_lr(:, 2), Qs_lr(:, 2), Qb_lr{2}, []);
    
        Z1_L = exp(-1i * 2 * pi * reshape(Qp_lr(:, 1), [], 1, 1) .* (reshape(z, 1, 1, Nz) - reshape(Qnp_lr(:, 1), [], 1, 1)));
        Z1_R = exp(-1i * 2 * pi * reshape(Qp_lr(:, 2), [], 1, 1) .* (reshape(z, 1, 1, Nz) - reshape(Qnp_lr(:, 2), [], 1, 1)));
    
        xi1_L = real(reshape(xi_ref(:, 1), nb_samples, 1, 1) .* Z1_L .* Y1) .* reshape(xim_lr(:, 1), [], 1, 1);
        xi1_R = real(reshape(xi_ref(:, 2), nb_samples, 1, 1) .* Z1_R .* Y1) .* reshape(xim_lr(:, 2), [], 1, 1);
    
        raw_L = xi0_L + xi1_L;
        raw_R = xi0_R + xi1_R;
        gap = raw_L + raw_R;
        overlap = min(0, gap);
    
        xi_L = raw_L - 0.5 * overlap;
        xi_R = raw_R - 0.5 * overlap;
        xi = cat(4, xi_L, xi_R);
    
        w = min(max(0, gap), [], 3);
        tf_contact = double(gap <= 0);
    end
    
    % Glottal area & contact area
    g = w(:, 1:end-1) + w(:, 2:end);
    ag = sum(g, 2) .* (L ./ (2 * (Ny - 1)));
    
    xminus = sum(sum( ...
        tf_contact(:, 1:end-1, 1:end-1) + tf_contact(:, 2:end, 1:end-1) + ...
        tf_contact(:, 1:end-1, 2:end)   + tf_contact(:, 2:end, 2:end), 2), 3);
    dy = L / (Ny - 1);
    dz = T / (Nz - 1);
    contact_area = (dy .* dz / 4) .* xminus;
    
    vf = lt_vf_ag(ag, L, C);
    vf.type = 'kinematic';
    vf.asymmetric = asymmetric;
    vf.fo = fo_val;
    vf.phi = phi;
    vf.thickness = T;
    vf.xi = xi;
    vf.glottal_widths = w;
    vf.contact_area = contact_area;
end

function xi0 = compute_xi0_side(nb_samples, Ny, Nz, Y0, z, xim, Qa, Qs, Qb, xi0_in)
    if ~isempty(xi0_in)
        if isvector(xi0_in), xi0_in = xi0_in(:).'; end
        n_pts = size(xi0_in, 2);
        if n_pts == 3
            bulging = true;
            xi01 = xi0_in(:, 1); xib = xi0_in(:, 2); xi02 = xi0_in(:, 3);
        elseif n_pts == 2
            xi01 = xi0_in(:, 1); xi02 = xi0_in(:, 2);
            bulging = ~isempty(Qb);
            if bulging
                delta_xi0 = abs((xi01 - xi02) / 2);
                xib = min(xi01, xi02) + (1 - Qb) .* delta_xi0;
            end
        else
            error('lt_vf_kinematic:InvalidXi0', 'xi0 must have 2 or 3 columns.');
        end
    else
        xi02 = xim .* Qa;
        xi01 = Qs .* xim + xi02;
        bulging = ~isempty(Qb);
        if bulging
            delta_xi0 = abs((xi01 - xi02) / 2);
            xib = min(xi01, xi02) + (1 - Qb) .* delta_xi0;
        end
    end

    if bulging
        Z_basis = [ones(1, Nz); z; z.^2];
        M_inv = [1, 0, 0; -3, 4, -1; 2, -4, 2];
        if isscalar(xi01) && isscalar(xib) && isscalar(xi02)
            coeffs = M_inv * [xi01; xib; xi02];
            xi0_yz = Y0 * (coeffs.' * Z_basis);
            xi0 = repmat(reshape(xi0_yz, 1, Ny, Nz), nb_samples, 1, 1);
        else
            coeffs = [expand_to_n(xi01, nb_samples), expand_to_n(xib, nb_samples), expand_to_n(xi02, nb_samples)] * (M_inv.');
            xi0_z = coeffs * Z_basis;
            xi0 = reshape(Y0, 1, Ny, 1) .* reshape(xi0_z, nb_samples, 1, Nz);
        end
    else
        Z_basis = [ones(1, Nz); z];
        M_inv = [1, 0; -1, 1];
        if isscalar(xi01) && isscalar(xi02)
            coeffs = M_inv * [xi01; xi02];
            xi0_yz = Y0 * (coeffs.' * Z_basis);
            xi0 = repmat(reshape(xi0_yz, 1, Ny, Nz), nb_samples, 1, 1);
        else
            coeffs = [expand_to_n(xi01, nb_samples), expand_to_n(xi02, nb_samples)] * (M_inv.');
            xi0_z = coeffs * Z_basis;
            xi0 = reshape(Y0, 1, Ny, 1) .* reshape(xi0_z, nb_samples, 1, Nz);
        end
    end
end

function M = expand_lr(x, N)
    if isscalar(x)
        M = repmat(x, N, 2);
    elseif size(x, 1) == 1 && size(x, 2) == 2
        M = repmat(x, N, 1);
    elseif size(x, 2) == 1
        M = repmat(x(:), 1, 2);
    else
        M = x(:, 1:2);
    end
end

function v = expand_to_n(x, N)
    if isscalar(x)
        v = repmat(x, N, 1);
    else
        v = x(:);
    end
end

function L_cm = fo_to_L_titze(fo, L0, A, B, rho)
    b = 1 ./ (2 * fo .* sqrt(rho / A) * exp(B / 2));
    c = -B / (2 * L0 * 1e-2);
    x = b .* c;

    if exist('lambertw', 'file')
        w = zeros(size(x));
        pos = x > 0;
        if any(pos), w(pos) = real(lambertw(0, x(pos))); end
        if any(~pos), w(~pos) = real(lambertw(-1, x(~pos))); end
    else
        w = zeros(size(x));
        for k = 1:numel(x)
            xk = x(k);
            if xk > 0
                wk = log(1 + xk);
            else
                wk = log(-xk) - log(-log(-xk));
            end
            for iter = 1:25
                ew = exp(wk);
                f = wk * ew - xk;
                fp = ew * (wk + 1);
                wk = wk - f / (fp - f * (wk + 2) / (2 * wk + 2));
            end
            w(k) = wk;
        end
    end
    L_cm = (w / c) * 1e2;
end