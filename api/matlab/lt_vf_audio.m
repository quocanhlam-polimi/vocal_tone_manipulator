function [vf, nb_samples, audio_rs] = lt_vf_audio(audio_in, fs_in, mode, opts, C)
    % Prepare an arbitrary audio signal for lt_sim across linear or nonlinear modes.
    %
    %   mode : 'linear_ug'        - Linear vocal tract filter (closed glottis)
    %          'glottis_pressure' - Nonlinear Bernoulli orifice driven by audio pressure
    %          'glottis_area'     - Nonlinear glottis with audio-modulated area Ag(t)
    %          'linear_shunt'     - Linear filter with two-way subglottal coupling
    %   opts : .normalize  (default true)  - normalize input peak to 1.0
    %          .length     (default 1.6)   - vocal fold length in cm
    %          .ug_scale   (default 350)   - peak volume velocity in cm^3/s ('linear_ug', 'linear_shunt')
    %          .p_scale    (default 6000)  - peak acoustic driving pressure in dyn/cm^2 ('glottis_pressure')
    %          .ag0        (default 0.05)  - baseline glottal area in cm^2 ('glottis_pressure', 'glottis_area')
    %          .ag_scale   (default 0.08)  - area modulation depth in cm^2 ('glottis_area')
    %          .env_ag     (default 0.0)   - envelope-coupled glottal area gain in cm^2 ('glottis_pressure')
    %          .env_tau    (default 0.015) - envelope follower time constant in s
    
    if nargin < 2 || isempty(fs_in), C_def = lt_constants(); fs_in = C_def.fs; end
    if nargin < 3 || isempty(mode), mode = 'linear_ug'; end
    if nargin < 4 || isempty(opts), opts = struct(); end
    if nargin < 5 || isempty(C), C = lt_constants(); end
    
    normalize = true;
    vf_len    = C.male_vf_params.L0;
    ug_scale  = 350.0;
    p_scale   = 6000.0;
    ag0       = 0.05;
    ag_scale  = 0.08;
    env_ag    = 0.0;
    env_tau   = 0.015;
    
    if isfield(opts, 'normalize'), normalize = logical(opts.normalize); end
    if isfield(opts, 'length'),    vf_len    = opts.length; end
    if isfield(opts, 'ug_scale'),  ug_scale  = opts.ug_scale; end
    if isfield(opts, 'p_scale'),   p_scale   = opts.p_scale; end
    if isfield(opts, 'ag0'),       ag0       = opts.ag0; end
    if isfield(opts, 'ag_scale'),  ag_scale  = opts.ag_scale; end
    if isfield(opts, 'env_ag'),    env_ag    = opts.env_ag; end
    if isfield(opts, 'env_tau'),   env_tau   = opts.env_tau; end
    
    % Convert to mono column vector & resample to C.fs
    x = double(audio_in);
    if size(x, 2) > 1 && size(x, 1) > 1
        x = mean(x, 2);
    else
        x = x(:);
    end
    
    if fs_in ~= C.fs
        if exist('resample', 'file')
            [p_up, q_dn] = rat(C.fs / fs_in, 1e-6);
            x = resample(x, p_up, q_dn);
        else
            t_old = (0:numel(x)-1).' / fs_in;
            t_new = (0:round(t_old(end) * C.fs)).' / C.fs;
            x = interp1(t_old, x, t_new, 'pchip', 0.0);
        end
    end
    
    if normalize
        pk = max(abs(x));
        if pk > 0
            x = x / pk;
        end
    end
    
    nb_samples = numel(x);
    audio_rs = x;
    
    % Optional smooth amplitude envelope [0, 1]
    if env_ag > 0
        alpha_env = 1 - exp(-1 / max(1, env_tau * C.fs));
        env = filter(alpha_env, [1, -(1 - alpha_env)], abs(x));
        if max(env) > 0
            env = env / max(env);
        end
    else
        env = zeros(nb_samples, 1);
    end
    
    switch lower(char(mode))
        case 'linear_ug'
            vf = lt_vf_ug(ug_scale * x, vf_len, C);
    
        case 'linear_shunt'
            vf = lt_vf_ug(ug_scale * x, vf_len, C);
            vf.type = 'shunt';
    
        case 'glottis_pressure'
            ag_vec = max(0.0, ag0 + env_ag * env);
            vf = lt_vf_ag(ag_vec, vf_len, C);
            vf.type = 'audio_glottis';
            vf.p_drive = p_scale * x;
    
        case 'glottis_area'
            ag_vec = max(0.0, ag0 + ag_scale * x);
            vf = lt_vf_ag(ag_vec, vf_len, C);
    
        otherwise
            error('lt_vf_audio:UnknownMode', 'Unknown audio mode: %s', mode);
    end
end