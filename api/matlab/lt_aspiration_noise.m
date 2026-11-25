function anoise = lt_aspiration_noise(nb_samples, vf_length, mode, opts, C)
    % Turbulent aspiration noise generator
    % mode: 'letalker' or 'klatt'
    
    if nargin < 3 || isempty(mode), mode = 'none'; end
    if nargin < 4 || isempty(opts), opts = struct(); end
    if nargin < 5 || isempty(C), C = lt_constants(); end
    
    anoise.mode = lower(mode);
    if strcmp(anoise.mode, 'none')
        return;
    end
    
    REc = C.noise_REc;
    if isfield(opts, 'REc'), REc = opts.REc; end
    anoise.RE2b = REc^2;
    anoise.nuL_inv = 1 ./ (C.nu * vf_length(:));
    
    switch anoise.mode
        case 'letalker'
            psd_level = C.noise_psd_level;
            if isfield(opts, 'psd_level'), psd_level = opts.psd_level; end
            Wn = C.noise_bpass.Wn;
            ord = C.noise_bpass.order;
            if isfield(opts, 'Wn'), Wn = opts.Wn; end
            if isfield(opts, 'order'), ord = opts.order; end
    
            if exist('butter', 'file')
                [b, a] = butter(ord, Wn / (C.fs / 2), 'bandpass');
            else
                % Fallback 2nd-order digital biquad bandpass
                f0 = sqrt(Wn(1) * Wn(2));
                bw = Wn(2) - Wn(1);
                w0 = 2 * pi * f0 / C.fs;
                alpha = sin(w0) * sinh(log(2)/2 * (bw / f0) * w0 / sin(w0));
                b = [alpha, 0, -alpha] / (1 + alpha);
                a = [1, -2 * cos(w0) / (1 + alpha), (1 - alpha) / (1 + alpha)];
            end
    
            % Discard filter startup transient (matches ColoredNoiseGenerator)
            n_trans = 2048;
            inno = sqrt(psd_level) * sqrt(12) * (rand(nb_samples + n_trans, 1) - 0.5);
            nf_full = filter(b, a, inno);
            anoise.nf = nf_full(n_trans + 1:end);
    
        case 'klatt'
            psd_level = 5^2;
            if isfield(opts, 'psd_level'), psd_level = opts.psd_level; end
            anoise.alpha = 0.5;
            if isfield(opts, 'alpha'), anoise.alpha = opts.alpha; end
    
            b = 0.25;
            a = [1, -0.75];
            n_trans = 256;
            inno = sqrt(psd_level) * randn(nb_samples + n_trans, 1);
            nf_full = filter(b, a, inno);
            anoise.nf = nf_full(n_trans + 1:end);
    
        otherwise
            error('Unknown aspiration noise mode: %s', mode);
    end
end