function C = lt_constants()
    % Default physical and model constants.
    
    % Standard constants
    C.c = 35000;            % speed of sound in cm/s
    C.rho_air = 0.00114;    % air density in g/cm^3
    C.rho_tis = 1.04;       % tissue density in g/cm^3
    C.mu = 0.000186;        % air viscosity in dyne-s/cm^2 (= Pa·s = kg/(m·s))
    C.nu = C.mu / C.rho_air;% kinematic viscosity in cm^2/s (matches Element.nu())
    C.fs = 44100;           % default sampling rate in Hz
    C.PL = 7840;            % def. subglottal driving pressure (dyn/cm^2)
    
    % Kinematic vocal fold parameters (Titze 1984 / 1989)
    % fo2L[1] in [kPa]
    C.male_vf_params = struct('L0', 1.42, 'T0', 0.3, 'fo2L', [4.0, 9.4], 'xim', 0.12);
    C.female_vf_params = struct('L0', 0.86, 'T0', 0.2, 'fo2L', [5.5, 7.6], 'xim', 0.10);
    C.kinematic_params = struct('Qa', 0.3, 'Qs', 2.0, 'Qb', 0, 'Qp', 0.2, 'Qnp', 0.7);
    
    % Aspiration noise defaults
    C.noise_REc = 1200.0;
    C.noise_psd_level = (4e-6)^2 / 12;
    C.noise_bpass = struct('order', 2, 'Wn', [300, 3000], 'btype', 'bandpass');
    C.noise_dist = 'uniform';
    
    % Vocal tract defaults
    C.vt_atten = 0.002;
    C.vocaltract_resolution = C.c / (2 * C.fs);
end