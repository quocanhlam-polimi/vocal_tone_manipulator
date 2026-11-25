function y = lt_main(audio_in, fs_in, cfg)
    %% RUN_LETALKER_AUDIO_TEMPLATE
    % Consolidated configuration template for processing an arbitrary audio input
    % through MATLAB LeTalker using `lt_vf_audio.m` and `lt_sim.m`.
    % Contains ONLY parameters relevant to audio-driven synthesis.
    
    %% ========================================================================
    %  1. MASTER USER CONFIGURATION (`cfg`)
    %  ========================================================================
    
    % --- A. Audio Input Source ---
    audio_in = lt_taper(audio_in, 0.02, -0.02, 0.01, 0.01, 'raised_cos', fs_in); % fade in to avoid clicks
    
    %% ========================================================================
    %  2. BUILD VOCAL FOLD INPUT STRUCT (`lt_vf_audio`)
    %  ========================================================================
    C = lt_constants();
    C.fs = cfg.input.fs_sim;
    C.vocaltract_resolution = C.c / (2 * C.fs);
    C.vt_atten = cfg.vt.atten;
    C.noise_bpass.Wn = cfg.noise.band_hz;
    C.noise_bpass.order = cfg.noise.filter_order;
    C.noise_dist = cfg.noise.dist;
       
    opts_audio = struct( ...
        'normalize', cfg.audio.normalize, ...
        'length',    cfg.audio.length, ...
        'ug_scale',  cfg.audio.ug_scale, ...
        'p_scale',   cfg.audio.p_scale, ...
        'ag0',       cfg.audio.ag0, ...
        'ag_scale',  cfg.audio.ag_scale, ...
        'env_ag',    cfg.audio.env_ag, ...
        'env_tau',   cfg.audio.env_tau);
    
    [vf, N, x_rs] = lt_vf_audio(audio_in, fs_in, cfg.audio.mode, opts_audio, C);
    
    %% ========================================================================
    %  3. BUILD LUNGS & VOCAL TRACT (MATCHED TO RESAMPLED LENGTH `N`)
    %  ========================================================================
    pl_vec = cfg.lungs.pressure * ones(N, 1);
    if cfg.lungs.shimmer_pct ~= 0 || cfg.lungs.flutter_pct ~= 0
        pl_vec = lt_perturb(pl_vec, 0.0, cfg.lungs.shimmer_pct, cfg.lungs.flutter_pct, cfg.lungs.bw_hz, C.fs);
    end
    if cfg.lungs.taper_enable
        pl_vec = lt_taper(pl_vec, cfg.lungs.t_on, cfg.lungs.t_off, ...
            cfg.lungs.tau_on, cfg.lungs.tau_off, cfg.lungs.transition_type, C.fs);
    end
    lungs = lt_lungs(N, pl_vec, cfg.lungs.mode, C);
    
    if cfg.vt.dynamic
        vt_areas = repmat(lt_get_area(cfg.vt.vowels{1}), N, 1);
        for v = 2:numel(cfg.vt.vowels)
            w = lt_step(N, cfg.vt.t_trans(v - 1), [0; 1], cfg.vt.transition_type, cfg.vt.tau, C.fs);
            vt_areas = (1 - w) .* vt_areas + w * lt_get_area(cfg.vt.vowels{v});
        end
    else
        vt_areas = lt_get_area(cfg.vt.vowel) * cfg.vt.area_scale;
    end
    
    if cfg.vt.resample_enable
        [vt_areas, L_vt_cm] = lt_resample_area(vt_areas, cfg.vt.target, ...
            cfg.vt.target_type, cfg.vt.resample_method, C);
        fprintf('Resampled vocal tract: %d sections (%.2f cm)\n', size(vt_areas, 2), L_vt_cm);
    end
    
    noise_opts = struct('REc', cfg.noise.REc, 'psd_level', cfg.noise.psd_level);
    if strcmpi(cfg.noise.mode, 'klatt') && ~isempty(cfg.noise.alpha)
        noise_opts.alpha = cfg.noise.alpha;
    end
    
    %% ========================================================================
    %  4. RUN WAVE-REFLECTION SIMULATION (`lt_sim`)
    %  ========================================================================
    [pout, res] = lt_sim(N, vf, vt_areas, cfg.trachea.areas, lungs, ...
        cfg.noise.mode, noise_opts, cfg.output.log_sections, C, cfg.lips.mode);
    
    %% ========================================================================
    %  5. VISUALIZATION & PLAYBACK
    %  ========================================================================
    y = pout;
end