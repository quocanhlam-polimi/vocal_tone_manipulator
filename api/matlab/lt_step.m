function y = lt_step(nb_samples, transition_times, levels, transition_type, tau, fs, n0)
    % Piecewise step/transition envelope generator (StepGenerator.py)
    % transition_type: 'step' | 'linear' | 'raised_cos' (default) | 'exp_decay' | 'exp_decay_rev' | 'logistic' | 'atan' | 'tanh' | 'erf'
    
    if nargin < 4 || isempty(transition_type), transition_type = 'raised_cos'; end
    if nargin < 5 || isempty(tau), tau = 0.002; end
    if nargin < 6 || isempty(fs), C = lt_constants(); fs = C.fs; end
    if nargin < 7 || isempty(n0), n0 = 0; end
    
    t = ((n0:(n0 + nb_samples - 1)).') / fs;
    times = transition_times(:).';
    n_steps = numel(times);
    
    if ischar(transition_type) || (isstring(transition_type) && isscalar(transition_type))
        types = repmat({char(transition_type)}, 1, n_steps);
    else
        transition_type = cellstr(transition_type(:).');
        types = repmat(transition_type, 1, ceil(n_steps / numel(transition_type)));
    end
    
    taus = repmat(tau(:).', 1, ceil(n_steps / numel(tau)));
    
    % levels has size [n_steps+1, D]
    if isvector(levels) && numel(levels) == (n_steps + 1)
        levels = levels(:);
    end
    D = size(levels, 2);
    y = repmat(levels(1, :), nb_samples, 1);
    
    for s = 1:n_steps
        t0 = times(s);
        dx = levels(s + 1, :) - levels(s, :);
        tc = taus(s);
        tp = types{s};
        step_val = zeros(nb_samples, 1);
    
        switch tp
            case 'step'
                step_val(t > t0) = 1.0;
    
            case 'linear'
                dt = tc / 2;
                ta = t0 - dt; tb = t0 + dt;
                step_val(t >= tb) = 1.0;
                idx = (t >= ta) & (t < tb);
                step_val(idx) = (t(idx) - ta) / tc;
    
            case 'raised_cos'
                a = (pi / 2) * tc;
                omega = pi / a;
                ta = t0 - a / 2; tb = t0 + a / 2;
                step_val(t >= tb) = 1.0;
                idx = (t >= ta) & (t < tb);
                step_val(idx) = 0.5 * (1 + sin(omega * (t(idx) - t0)));
    
            case 'exp_decay'
                tau_e = (2 / pi) * tc;
                t0_e = t0 + log(0.5) * tau_e;
                idx = t >= t0_e;
                step_val(idx) = 1 - exp(-(t(idx) - t0_e) / tau_e);
    
            case 'exp_decay_rev'
                tau_e = (2 / pi) * tc;
                t0_e = t0 - log(0.5) * tau_e;
                idx = t < t0_e;
                step_val(idx) = exp((t(idx) - t0_e) / tau_e);
                step_val(~idx) = 1.0;
    
            case 'logistic'
                a = tc / 4;
                step_val = 1 ./ (1 + exp(-(t - t0) / a));
    
            case 'atan'
                a = tc / pi;
                step_val = 0.5 + atan((t - t0) / a) / pi;
    
            case 'tanh'
                a = tc / 2;
                step_val = 0.5 * (1 + tanh((t - t0) / a));
    
            case 'erf'
                a = tc / sqrt(pi);
                step_val = 0.5 * (1 + erf((t - t0) / a));
    
            otherwise
                error('Unknown transition_type: %s', tp);
        end
    
        y = y + step_val * dx;
    end
    
    if D == 1
        y = y(:);
    end
end