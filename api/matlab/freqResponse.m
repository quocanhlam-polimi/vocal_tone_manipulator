%% Freq Response analyzer
clearvars; close all; clc;
C = lt_constants();

%% Model params
input_mode   = 'sweep';             % 'sweep' (synchronized ESS) or 'sine' (single tone)
vowel        = 'aw';                % 'aa','ii','uu','ae','ih','eh','ah','aw','uh','oo','trach'
glottis_mode = 'glottis_pressure';  % 'glottis_pressure', 'glottis_area', 'linear_ug', 'linear_shunt'
lung_press   = 7840.0;              % DC subglottal bias in dyn/cm^2 (0 = odd harmonics only; 7840 = odd + even)
anoise_mode  = 'letalker';              % 'none', 'letalker', or 'klatt'

% Glottal / source scaling options
vf_opts = struct( ...
    'normalize', false, ...         % Keep exact amplitude calibration for H(f) = Y(f)/X(f)
    'ag0',       0.05,  ...         % Baseline glottal area (cm^2)
    'p_scale',   9000,  ...         % Driving pressure amplitude (dyn/cm^2) for 'glottis_pressure'
    'ag_scale',  0.08,  ...         % Area modulation depth (cm^2) for 'glottis_area'
    'ug_scale',  350);              % Flow scale (cm^3/s) for 'linear_ug' / 'linear_shunt'

%% Inputs
switch lower(input_mode)
    case 'sine'
        % Params
        sine_f0 = 150.0;               % Fundamental frequency (Hz)
        sine_dur = 1.2;                 % Duration (s)

        N_sig = round(sine_dur * C.fs);
        t = (0:N_sig - 1).' / C.fs;
        x_in = sin(2 * pi * sine_f0 * t);
        x_in = lt_taper(x_in, 0.02, -0.02, 0.01, 0.01, 'raised_cos', C.fs);
        sweep_info = struct();

    case 'sweep'
        % Params
        sweep_f1 = 20;                % Start frequency (Hz)
        sweep_f2 = 20000;             % Stop frequency (Hz)
        sweep_dur = 10;                 % Active sweep duration (s)
        tail_dur = 1;                 % Zero-padded ring-down tail (s)
        max_harm = 5;                   % Highest harmonic order to separate (H2..H5)

        [x_in, sweep_info] = SSS(sweep_f1, sweep_f2, sweep_dur, tail_dur, C.fs);

    otherwise
        error('Unknown input_mode: %s. Use ''sine'' or ''sweep''.', input_mode);
end

%% Model 
[vf, N, x_rs] = lt_vf_audio(x_in, C.fs, glottis_mode, vf_opts, C);
[pout, res] = lt_sim(N, vf, vowel, 'trach', lung_press, anoise_mode, struct(), false, C);

play_audio = false;
if play_audio
    soundsc(x_rs, C.fs);
    pause(1);
    soundsc(pout, C.fs);
end

%% Frequency analyzer
switch lower(input_mode)
    case 'sine'
        
        idx_ss = round(0.20 * C.fs) : round((sine_dur - 0.15) * C.fs);
        M = numel(idx_ss);
        win = hann(M);
        cg  = sum(win) / M; % gain of Hann window
        nfft = 2^nextpow2(max(32768, M * 4));
        f_ax = (0:nfft/2).' * (C.fs / nfft);

        X = fft(x_rs(idx_ss) .* win, nfft) / (M * cg);
        Y = fft(pout(idx_ss) .* win, nfft) / (M * cg);

        X_pos = X(1:nfft/2 + 1);
        Y_pos = Y(1:nfft/2 + 1);

        % --- Step A: Spectral Subtraction in dB (Y_dB - X_dB) ---
        % Yields exact linear transfer gain |H(f0)| at the excitation frequency
        X_db = 20 * log10(abs(X_pos) + eps);
        Y_db = 20 * log10(abs(Y_pos) + eps);
        H_sub_db = 20 * log10(abs(Y_pos./X_pos) + eps);

        % Locate f0
        [~, k_f0] = min(abs(f_ax - sine_f0));
        H1_gain_db  = H_sub_db(k_f0);
        H1_phase_dg = rad2deg(angle(Y_pos(k_f0) / X_pos(k_f0)));

        % Extract harmonics (without f0)
        H1_complex = Y_pos(k_f0) / X_pos(k_f0);
        Y_harm_only = Y_pos - H1_complex * X_pos;
        Y_harm_db   = 20 * log10(abs(Y_harm_only) + 1e-12);

        % Harmonics
        n_harms = min(16, floor((C.fs / 2) / sine_f0));
        harm_freqs = (1:n_harms).' * sine_f0;
        harm_abs_db = zeros(n_harms, 1);
        harm_rel_db = zeros(n_harms, 1);

        for h = 1:n_harms
            band = abs(f_ax - harm_freqs(h)) <= 6.0;
            harm_abs_db(h) = max(Y_db(band));
        end

        % THD
        h1_lin  = 10^(harm_abs_db(1) / 20);
        hd_lin  = 10.^(harm_abs_db(2:end) / 20);
        thd_pct = 100 * sqrt(sum(hd_lin.^2)) / max(h1_lin, eps);

        % Figures
        figure(1)
        subplot(2, 1, 1);
        semilogx(f_ax, X_db, 'g', 'LineWidth', 1.1); hold on;
        semilogx(f_ax, Y_db, 'b', 'LineWidth', 1.2); hold off;
        xlim([20, 10000]); ylim([-100, max(Y_db) + 10]); grid on;
        legend('Input', 'Output', 'Location', 'northeast');
        title('Input and Output Spectrum');
        xlabel('Frequency (Hz)'); ylabel('Magnitude (dB)');

        subplot(2, 1, 2);
        semilogx(f_ax, Y_harm_db, 'r', 'LineWidth', 1.2); hold on;
        xlim([20, 10000]); ylim([-100, max(Y_db) + 10]); grid on;
        legend('Harmonics', 'Location', 'northeast');
        title(sprintf('Isolated Nonlinear Harmonics (THD = %.2f%%)', thd_pct));
        xlabel('Frequency (Hz)'); ylabel('Magnitude (dB)');


    case 'sweep'
        % Modified from Novak et al. 2015
        nfft = 2^nextpow2(N * 2);
        f_ax = (0:nfft/2).' * (C.fs / nfft);

        X = fft(x_rs, nfft);
        Y = fft(pout, nfft);

        in_band = (f_ax >= sweep_f1) & (f_ax <= sweep_f2);
        in_band_full = [in_band; flipud(in_band(2:end-1))];
        reg = zeros(nfft, 1);
        reg(in_band_full) = 1e-8 * max(abs(X).^2);
        reg(~in_band_full) = 1e-2 * max(abs(X).^2);

        H_total = (Y .* conj(X)) ./ (abs(X).^2 + reg);

        % Total impulse response via IFFT:
        %   - Linear IR h1(t) sits at t >= 0 (index 1)
        %   - k-th harmonic IR hk(t) sits at negative time -L*ln(k) (wrapped to end of buffer)
        h_total = real(ifft(H_total));

        % Linear Frequency Response by windowing causal IR [0 .. 100 ms]
        ir_len = round(0.060 * C.fs);
        h1 = zeros(nfft, 1);
        h1(1:ir_len) = h_total(1:ir_len) .* tukeywin_local(ir_len, 0.1, true);
        H1 = fft(h1, nfft);
        H1_db = 20 * log10(abs(H1(1:nfft/2 + 1)) + eps);
        H1_phase = unwrap(angle(H1(1:nfft/2 + 1)));

        % Higher-Order Harmonic Impulse Responses hk(t) -> Hk(f)
        L = sweep_info.L;
        Hk_db = zeros(nfft/2 + 1, max_harm);
        Hk_db(:, 1) = H1_db;

        for k = 2:max_harm
            dt_k = L * log(k); % Novak/Farina time shift (s)
            center_idx = nfft - round(dt_k * C.fs) + 1;

            % Window length bounded by spacing to adjacent harmonic order (k+1)
            dt_next = L * log((k + 1) / k);
            win_len = min(round(0.045 * C.fs), floor(0.75 * dt_next * C.fs));
            pre_len = round(0.15 * win_len);
            post_len = win_len - pre_len;

            idx_start = max(1, center_idx - pre_len);
            idx_end = min(nfft, center_idx + post_len - 1);
            seg_len = idx_end - idx_start + 1;

            hk = zeros(nfft, 1);
            hk(1:seg_len) = h_total(idx_start:idx_end) .* hann(seg_len);
            Hk = fft(hk, nfft);
            Hk_db(:, k) = 20 * log10(abs(Hk(1:nfft/2 + 1)) + eps);
        end

        % Figure
        figure(2)

        % subplot(2, 1, 1);
        % semilogx(f_ax(in_band), rad2deg(H1_phase(in_band)), 'b', 'LineWidth', 1.3);
        % xlim([20, 10000]); grid on;
        % title('Unwrapped Linear Phase Response \angle H_1(f)');
        % xlabel('Frequency (Hz)'); ylabel('Phase (deg)');
        % 
        % subplot(2, 1, 2);
        semilogx(f_ax, 20*log10( abs( (X(1:end/2+1)) + eps) ), 'k'); hold on;
        cmap = lines(max_harm);
        leg_entries = cell(1, max_harm);
        for k = 1:max_harm
            valid_f = in_band & (f_ax <= sweep_f2 / k);
            semilogx(f_ax(valid_f), Hk_db(valid_f, k), 'Color', cmap(k, :), 'LineWidth', 1.3); hold on;
            if k == 1
                leg_entries{k} = 'H1(f) Linear';
            else
                leg_entries{k} = sprintf('H%d(f) %d-th Harmonic Kernel', k, k);
            end
        end
        xlim([20, 10000]);
        ylim([max(H1_db(in_band)) - 75, max(H1_db(in_band)) + 8]);
        grid on;
        legend(['Input', leg_entries], 'Location', 'northwest');
        title(sprintf('Linear & Harmonic Responses (%s, P_L = %.0f)', glottis_mode, lung_press), 'Interpreter', 'none');
        xlabel('Excitation Frequency f (Hz)'); ylabel('Magnitude (dB)');
end

%% Local functions

function [x_pad, info] = SSS(f1, f2, dur, tail_dur, fs)

    L_raw = dur / log(f2 / f1);

    k_sync = max(1, round(f1 * L_raw));
    L = k_sync / f1;
    T_exact = L * log(f2 / f1);

    N_active = round(T_exact * fs);
    t = (0:N_active - 1).' / fs;

    phi = 2 * pi * f1 * L * (exp(t / L) - 1.0);
    x = sin(phi);

    % Short fade-in/out in sweep edges to prevent spectral leakage
    x = lt_taper(x, 0.015, -0.015, 0.008, 0.008, 'raised_cos', fs);

    N_tail = round(tail_dur * fs);
    x_pad = [x; zeros(N_tail, 1)];

    info.L = L;
    info.T_exact = T_exact;
    info.f1 = f1;
    info.f2 = f2;
end

function w = tukeywin_local(N, alpha, right_only)
    %%% AI help %%%

    % Pure-MATLAB Tukey window (with optional right-side-only taper for causal IRs)
    n = (0:N-1).' / max(1, N - 1);
    w = ones(N, 1);
    if right_only
        idx = n >= (1 - alpha);
        w(idx) = 0.5 * (1 + cos(pi * (n(idx) - (1 - alpha)) / max(alpha, eps)));
    else
        idx1 = n < (alpha / 2);
        idx2 = n > (1 - alpha / 2);
        w(idx1) = 0.5 * (1 + cos(pi * (2 * n(idx1) / max(alpha, eps) - 1)));
        w(idx2) = 0.5 * (1 + cos(pi * (2 * n(idx2) / max(alpha, eps) - 2 / max(alpha, eps) + 1)));
    end
end