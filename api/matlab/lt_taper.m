function y = lt_taper(x, t_on, t_off, tau_on, tau_off, transition_type, fs, n0)
    % Smooth onset and/or offset tapering to a signal (TaperMixin.py).
    
    if nargin < 2, t_on = 0.002; end
    if nargin < 3, t_off = []; end
    if nargin < 4 || isempty(tau_on), tau_on = 0.004 / pi; end
    if nargin < 5 || isempty(tau_off), tau_off = 0.004 / pi; end
    if nargin < 6 || isempty(transition_type), transition_type = 'raised_cos'; end
    if nargin < 7 || isempty(fs), C = lt_constants(); fs = C.fs; end
    if nargin < 8 || isempty(n0), n0 = 0; end
    
    was_row = isrow(x) && numel(x) > 1;
    if was_row
        x = x(:);
    end
    
    nb_samples = size(x, 1);
    env = ones(nb_samples, 1);
    
    if ~isempty(t_on)
        env = env .* lt_step(nb_samples, t_on, [0.0; 1.0], transition_type, tau_on, fs, n0);
    end
    
    if ~isempty(t_off)
        if t_off < 0
            t_off = (n0 + nb_samples) / fs + t_off;
        end
        env = env .* lt_step(nb_samples, t_off, [1.0; 0.0], transition_type, tau_off, fs, n0);
    end
    
    y = x .* env;
    if was_row
        y = y.';
    end
end