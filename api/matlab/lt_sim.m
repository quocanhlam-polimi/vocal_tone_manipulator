function [pout, results] = lt_sim(nb_samples, vf, vt_areas, trach_areas, lung_pressure, anoise_mode, anoise_opts, log_sections, C, lips_mode)
    % Time-domain wave-reflection voice synthesis simulation (letalker.sim).
    %
    % Inputs:
    %   nb_samples    : number of samples to synthesize
    %   vf            : vocal fold struct from lt_vf_kinematic, lt_vf_3mass, lt_vf_ag, lt_vf_ug, or lt_vf_audio
    %   vt_areas      : supraglottal tract ('aa','ii',..., 1xK vector, or NxK matrix)
    %   trach_areas   : subglottal tract (default 'trach')
    %   lung_pressure : scalar dyn/cm^2 (default 7840), Nx1 vector, or struct from lt_lungs()
    %   anoise_mode   : 'none' (default), 'letalker', or 'klatt'
    %   anoise_opts   : struct of optional noise parameters (e.g., REc, psd_level)
    %   log_sections  : true to record internal tube pressures/flows (default false)
    %   C             : constants struct from lt_constants()
    %   lips_mode     : 'rl' (default), 'anechoic', or 'open'
    
    if nargin < 3 || isempty(vt_areas), vt_areas = 'aa'; end
    if nargin < 4 || isempty(trach_areas), trach_areas = 'trach'; end
    if nargin < 5, lung_pressure = []; end
    if nargin < 6 || isempty(anoise_mode), anoise_mode = 'none'; end
    if nargin < 7 || isempty(anoise_opts), anoise_opts = struct(); end
    if nargin < 8 || isempty(log_sections), log_sections = false; end
    if nargin < 9 || isempty(C), C = lt_constants(); end
    if nargin < 10 || isempty(lips_mode), lips_mode = 'rl'; end
    
    % 1. Initialize elements
    vt = lt_vocaltract(vt_areas, nb_samples, C.vt_atten, 1e-6, log_sections, C);
    trachea = lt_vocaltract(trach_areas, nb_samples, C.vt_atten, 1e-6, log_sections, C);
    lips = lt_lips(vt.output_area, lips_mode, C);
    if isstruct(lung_pressure)
        lungs = lung_pressure;
    else
        lungs = lt_lungs(nb_samples, lung_pressure, 'letalker', C);
    end
    lungs_is_open = strcmp(lungs.mode, 'open');
    
    vf_len = [];
    if isfield(vf, 'length'), vf_len = vf.length; end
    anoise = lt_aspiration_noise(nb_samples, vf_len, anoise_mode, anoise_opts, C);
    has_noise = ~strcmp(anoise.mode, 'none');
    
    % 2. Precompute glottal coupling parameters
    As_vec = trachea.output_area;
    Ae_vec = vt.input_area;
    rhoc = C.rho_air * C.c;
    rhoc2 = C.rho_air * C.c^2;
    c = C.c;
    
    if any(strcmp(vf.type, {'kinematic', 'ag', 'audio_glottis'}))
        ga = vf.ag;
        ke = 2 * (ga ./ Ae_vec) .* (1 - ga ./ Ae_vec);
        kt = 1 - ke;
        R_glott = ga .* (1 ./ As_vec + 1 ./ Ae_vec);
        Qa_glott = 4.0 * kt / rhoc2;
        a_glott = (ga * c) ./ kt;
        rhoca_eplx = rhoc ./ Ae_vec;
        rhoca_sg = rhoc ./ As_vec;
    elseif any(strcmp(vf.type, {'ug', 'shunt'}))
        rhoca_eplx = rhoc ./ Ae_vec;
        rhoca_sg = rhoc ./ As_vec;
    elseif strcmp(vf.type, '3mass')
        y_3m = zeros(6, 1);
        f_3m = zeros(3, 1);
        ag_3m = zeros(nb_samples + 1, 1);
        ag_3m(1) = max(0.0, 2 * vf.length(1) * min(vf.x0(1, 1:2)));
        ug_3m = zeros(nb_samples + 1, 1);
        psg_3m = zeros(nb_samples + 1, 1);
        peplx_3m = zeros(nb_samples + 1, 1);
        x_3m = zeros(nb_samples + 1, 3);
        x_3m(1, :) = vf.x0(1, :);
        f_hist_3m = zeros(nb_samples + 1, 2);
    end
    
    % 3. Preallocate outputs
    pout = zeros(nb_samples, 1);
    uout = zeros(nb_samples, 1);
    ug_out = zeros(nb_samples, 1);
    psg_out = zeros(nb_samples, 1);
    peplx_out = zeros(nb_samples, 1);
    unoise_out = zeros(nb_samples, 1);
    
    % Unpack tube states and coefficients
    vt_f_even = vt.s(1:vt.ns);
    vt_b_odd  = vt.s(vt.ns+1:end);
    vt_ns     = vt.ns;
    
    tr_f_even = trachea.s(1:trachea.ns);
    tr_b_odd  = trachea.s(trachea.ns+1:end);
    tr_ns     = trachea.ns;
    
    lips_s = lips.s;
    lips_mode_id = 1;
    if strcmp(lips.mode, 'anechoic')
        lips_mode_id = 2;
    elseif strcmp(lips.mode, 'open')
        lips_mode_id = 3;
    end
    
    % Wave variables between elements
    flung = 0.0; blung = 0.0;
    fsg = 0.0;   bsg = 0.0;
    feplx = 0.0; beplx = 0.0;
    flip = 0.0;  blip = 0.0;
    
    % 4. Main sample-by-sample WRA simulation loop
    for i = 1:nb_samples
        % --- A. VOCAL FOLDS ---
        switch vf.type
            case {'kinematic', 'ag'}
                Ri = R_glott(min(i, numel(R_glott)));
                Qai = Qa_glott(min(i, numel(Qa_glott)));
                ai = a_glott(min(i, numel(a_glott)));
                re_i = rhoca_eplx(min(i, numel(rhoca_eplx)));
                rs_i = rhoca_sg(min(i, numel(rhoca_sg)));
    
                Q = Qai * (fsg - beplx);
                if fsg < beplx
                    ai = -ai;
                    Q = -Q;
                end
                ug = ai * (sqrt(Ri^2 + Q) - Ri);
    
                if has_noise
                    un = step_noise(anoise, i, ug);
                    ug = ug + un;
                    unoise_out(i) = un;
                end
    
                feplx = beplx + ug * re_i;
                bsg   = fsg - ug * rs_i;
    
                ug_out(i) = ug;
                psg_out(i) = fsg + bsg;
                peplx_out(i) = feplx + beplx;
    
            case 'audio_glottis'
                Ri = R_glott(min(i, numel(R_glott)));
                Qai = Qa_glott(min(i, numel(Qa_glott)));
                ai = a_glott(min(i, numel(a_glott)));
                re_i = rhoca_eplx(min(i, numel(rhoca_eplx)));
                rs_i = rhoca_sg(min(i, numel(rhoca_sg)));
    
                dp_wave = (fsg - beplx) + 0.5 * vf.p_drive(min(i, numel(vf.p_drive)));
                Q = Qai * dp_wave;
                if dp_wave < 0
                    ai = -ai;
                    Q = -Q;
                end
                ug = ai * (sqrt(Ri^2 + Q) - Ri);
    
                if has_noise
                    un = step_noise(anoise, i, ug);
                    ug = ug + un;
                    unoise_out(i) = un;
                end
    
                feplx = beplx + ug * re_i;
                bsg   = fsg - ug * rs_i;
    
                ug_out(i) = ug;
                psg_out(i) = fsg + bsg;
                peplx_out(i) = feplx + beplx;
    
            case 'ug'
                ug = vf.ug_prescribed(min(i, numel(vf.ug_prescribed)));
                re_i = rhoca_eplx(min(i, numel(rhoca_eplx)));
                rs_i = rhoca_sg(min(i, numel(rhoca_sg)));
    
                if has_noise
                    un = step_noise(anoise, i, ug);
                    ug = ug + un;
                    unoise_out(i) = un;
                end
    
                feplx = beplx + ug * re_i;
                bsg   = fsg - ug * rs_i;
    
                ug_out(i) = ug;
                psg_out(i) = fsg + bsg;
                peplx_out(i) = feplx + beplx;
    
            case 'shunt'
                ug_in = vf.ug_prescribed(min(i, numel(vf.ug_prescribed)));
                if has_noise
                    un = step_noise(anoise, i, ug_in);
                    ug_in = ug_in + un;
                    unoise_out(i) = un;
                end
    
                As_i = As_vec(min(i, numel(As_vec)));
                Ae_i = Ae_vec(min(i, numel(Ae_vec)));
                Pg = (2 * As_i * fsg + 2 * Ae_i * beplx + rhoc * ug_in) / (As_i + Ae_i);
    
                feplx = Pg - beplx;
                bsg   = Pg - fsg;
    
                ug_out(i) = (Ae_i / rhoc) * (feplx - beplx);
                psg_out(i) = Pg;
                peplx_out(i) = Pg;
    
            case '3mass'
                Ae_i = Ae_vec(min(i, numel(Ae_vec)));
                As_i = As_vec(min(i, numel(As_vec)));
                zn_i = vf.zn(i);
                L_i  = vf.length(i);
                T_i  = vf.thickness(i);
                K_i  = vf.K_mat(:, :, i);
                B_i  = vf.B_mat(:, :, i);
                w_i  = vf.w(i, :).';
    
                [f_3m(1), f_3m(2), a1, a2] = calc_forces_3m( ...
                    psg_3m(i), peplx_3m(i), x_3m(i, 1), x_3m(i, 2), Ae_i, zn_i, L_i, T_i, vf.delta);
    
                dt = vf.dt;
                fw = f_3m .* w_i;
                k1 = dt * [y_3m(4:6); K_i * y_3m(1:3) + B_i * y_3m(4:6) + fw];
                yk = y_3m + 0.5 * k1;
                k2 = dt * [yk(4:6);   K_i * yk(1:3)   + B_i * yk(4:6)   + fw];
                yk = y_3m + 0.5 * k2;
                k3 = dt * [yk(4:6);   K_i * yk(1:3)   + B_i * yk(4:6)   + fw];
                yk = y_3m + k3;
                k4 = dt * [yk(4:6);   K_i * yk(1:3)   + B_i * yk(4:6)   + fw];
                y_3m = y_3m + (k1 + 2*k2 + 2*k3 + k4) / 6.0;
    
                ga = max(0.0, min(a1, a2));
                ag_3m(i + 1) = ga;
    
                ke = 2 * ga / Ae_i * (1 - ga / Ae_i);
                kt = 1 - ke;
                Astar = (As_i * Ae_i) / (As_i + Ae_i);
                R_3m = ga / Astar;
                Qa_3m = 4.0 * kt / rhoc2;
                a_3m = -ga * c / kt;
                Q_3m = Qa_3m * (fsg - beplx);
                if fsg < beplx
                    a_3m = -a_3m;
                    Q_3m = -Q_3m;
                end
                ug = a_3m * (R_3m - sqrt(R_3m^2 + Q_3m));
    
                if has_noise
                    un = step_noise(anoise, i, ug);
                    ug = ug + un;
                    unoise_out(i) = un;
                end
    
                feplx = beplx + ug * rhoc / Ae_i;
                bsg   = fsg - ug * rhoc / As_i;
    
                f_hist_3m(i + 1, :) = f_3m(1:2).';
                x0_next = vf.x0(min(i + 1, size(vf.x0, 1)), :);
                x_3m(i + 1, :) = x0_next + y_3m(1:3).';
                ug_3m(i + 1) = ug;
                psg_3m(i + 1) = fsg + bsg;
                peplx_3m(i + 1) = feplx + beplx;
        end
    
        % --- B. SUPRAGLOTTAL VOCAL TRACT ---
        idx_vt = min(i, size(vt.alph_odd, 1));
        ao = vt.alph_odd(idx_vt, :);
        ae = vt.alph_even(idx_vt, :);
        ro = vt.r_odd(idx_vt, :);
        re = vt.r_even(idx_vt, :);
    
        Psi = (vt_f_even - vt_b_odd) .* re;
        f_odd  = [feplx, vt_f_even + Psi];
        b_even = [vt_b_odd + Psi, blip];
    
        f_odd  = f_odd .* ao;
        b_even = b_even .* ae;
    
        if log_sections
            vt.p_sections(i, 1, 1:2:end) = f_odd;
            vt.p_sections(i, 2, 2:2:end) = b_even;
        end
    
        Psi = (f_odd - b_even) .* ro;
        f_odd  = f_odd + Psi;
        b_even = b_even + Psi;
    
        if log_sections
            vt.p_sections(i, 1, 2:2:end) = f_odd;
            vt.p_sections(i, 2, 1:2:end) = b_even;
        end
    
        f_odd  = f_odd .* ae;
        b_even = b_even .* ao;
    
        vt_f_even = f_odd(1:vt_ns);
        vt_b_odd  = b_even(2:end);
        flip      = f_odd(end);
        beplx     = b_even(1);
    
        % --- C. LIPS RADIATION ---
        idx_lp = min(i, numel(lips.area_over_rhoc));
        if lips_mode_id == 1
            idx_c = min(i, numel(lips.c1));
            c1 = lips.c1(idx_c);
            c2 = lips.c2(idx_c);
            c3 = lips.c3(idx_c);
    
            Po_new = c1 * lips_s(1) + (c2 - c1) * lips_s(3) + (1 + c3) * flip;
            b_new  = c1 * lips_s(2) + c2 * lips_s(3)        + c3 * flip;
            lips_s = [Po_new, b_new, flip];
        elseif lips_mode_id == 2 % 'anechoic'
            b_new  = 0.0;
            Po_new = flip;
        else % 'open'
            b_new  = -flip;
            Po_new = 0.0;
        end
    
        pout(i) = Po_new;
        uout(i) = lips.area_over_rhoc(idx_lp) * (flip - b_new);
        blip    = b_new;
    
        % --- D. LUNGS & SUBGLOTTAL TRACHEA ---
        pl_i = lungs.plung(min(i, numel(lungs.plung)));
        if lungs_is_open
            flung = pl_i;
        else
            flung = 0.9 * pl_i - 0.8 * blung;
        end
    
        idx_tr = min(i, size(trachea.alph_odd, 1));
        ao = trachea.alph_odd(idx_tr, :);
        ae = trachea.alph_even(idx_tr, :);
        ro = trachea.r_odd(idx_tr, :);
        re = trachea.r_even(idx_tr, :);
    
        Psi = (tr_f_even - tr_b_odd) .* re;
        f_odd  = [flung, tr_f_even + Psi];
        b_even = [tr_b_odd + Psi, bsg];
    
        f_odd  = f_odd .* ao;
        b_even = b_even .* ae;
    
        if log_sections
            trachea.p_sections(i, 1, 1:2:end) = f_odd;
            trachea.p_sections(i, 2, 2:2:end) = b_even;
        end
    
        Psi = (f_odd - b_even) .* ro;
        f_odd  = f_odd + Psi;
        b_even = b_even + Psi;
    
        if log_sections
            trachea.p_sections(i, 1, 2:2:end) = f_odd;
            trachea.p_sections(i, 2, 1:2:end) = b_even;
        end
    
        f_odd  = f_odd .* ae;
        b_even = b_even .* ao;
    
        tr_f_even = f_odd(1:tr_ns);
        tr_b_odd  = b_even(2:end);
        fsg       = f_odd(end);
        blung     = b_even(1);
    end
    
    % 5. Assemble results struct
    results.fs = C.fs;
    results.ts = (0:nb_samples-1).' / C.fs;
    results.pout = pout;
    results.uout = uout;
    results.plung = lungs.plung;
    results.unoise = unoise_out;
    
    if strcmp(vf.type, '3mass')
        results.ag = ag_3m(1:nb_samples);
        results.ug = ug_3m(1:nb_samples);
        results.psg = psg_3m(1:nb_samples);
        results.peplx = peplx_3m(1:nb_samples);
        results.x = x_3m(1:nb_samples, :);
        results.f = f_hist_3m(1:nb_samples, :);
    else
        if isfield(vf, 'ag'), results.ag = vf.ag; end
        if isfield(vf, 'contact_area'), results.contact_area = vf.contact_area; end
        if isfield(vf, 'glottal_widths'), results.glottal_widths = vf.glottal_widths; end
        if isfield(vf, 'fo'), results.fo = vf.fo; end
        results.ug = ug_out;
        results.psg = psg_out;
        results.peplx = peplx_out;
    end
    
    if log_sections
        results.vt_p_sections = squeeze(sum(vt.p_sections, 2));
        results.trachea_p_sections = squeeze(sum(trachea.p_sections, 2));
    end
end

function un = step_noise(anoise, i, ug)
    nuL_inv = anoise.nuL_inv(min(i, numel(anoise.nuL_inv)));
    RE2 = (ug * nuL_inv)^2;
    if strcmp(anoise.mode, 'letalker')
        if RE2 > anoise.RE2b
            un = (RE2 - anoise.RE2b) * anoise.nf(i);
        else
            un = 0.0;
        end
    else % 'klatt'
        if RE2 > anoise.RE2b
            un = anoise.nf(i);
        else
            un = anoise.alpha * anoise.nf(i);
        end
    end
end

function [f1, f2, a1, a2] = calc_forces_3m(psg, pe, xi1, xi2, Ae, zn, L, T, delta)
    znot = zn / T;
    xin = (1 - znot) * xi1 + znot * xi2;
    tangent = (xi1 - xi2) / T;
    
    if abs(tangent) < 1e-12
        zd = T;
        zc = T;
    else
        zd = min(T, max(0.0, -0.2 * xi1 / tangent));
        zc = min(T, max(0.0, zn + xin / tangent));
    end

    a1 = max(delta, 2 * L * xi1);
    a2 = max(delta, 2 * L * xi2);
    an = max(delta, 2 * L * xin);
    ad = min(a2, 1.2 * a1);
    
    ke = 2 * ad / Ae * (1 - ad / Ae);
    pkd = (psg - pe) / (1 - ke);
    ph = (psg + pe) / 2;
    
    if a1 > delta && a2 <= delta
        if zc >= zn
            f1 = L * zn * psg;
            f2 = L * ((zc - zn) * psg + (T - zc) * ph);
        else
            f1 = L * (zc * psg + (zn - zc) * ph);
            f2 = L * (T - zn) * ph;
        end
    elseif a1 <= delta && a2 > delta
        if zc < zn
            f1 = L * (zc * ph + (zn - zc) * pe);
            f2 = L * (T - zn) * pe;
        else
            f1 = L * zn * ph;
            f2 = L * ((zc - zn) * ph + (T - zc) * pe);
        end
    elseif a1 <= delta && a2 <= delta
        f1 = L * zn * ph;
        f2 = L * (T - zn) * ph;
    else
        if a1 < a2
            if zd <= zn
                f1 = L * (zn * psg - (zn - zd + (ad / a1) * zd) * pkd);
                f2 = L * (T - zn) * (psg - pkd);
            else
                f1 = L * zn * (psg - (ad^2 / (an * a1)) * pkd);
                f2 = L * ((T - zn) * psg - ((T - zd) + (ad / an) * (zd - zn)) * pkd);
            end
        else
            f1 = L * zn * (psg - (a2^2 / (an * a1)) * pkd);
            f2 = L * (T - zn) * (psg - (a2 / an) * pkd);
        end
    end
end