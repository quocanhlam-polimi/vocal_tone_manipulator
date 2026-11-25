function area = lt_get_area(name)
    % Load cross section area vector (cm^2) from bs_origvowels.mat / LeTalkerTrachea.mat
    % 'aa','ii','uu','ae','ih','eh','ah','aw','uh','oo','trach'
    
    
    persistent area_data
    if isempty(area_data)
        area_data = struct();
        base_dir = fileparts(mfilename('fullpath'));
        files = {'bs_origvowels.mat', 'LeTalkerTrachea.mat'};
        for k = 1:numel(files)
            fpath = fullfile(base_dir, files{k});
            if ~exist(fpath, 'file')
                fpath = files{k};
            end
            if exist(fpath, 'file')
                raw = load(fpath);
                fnames = fieldnames(raw);
                for j = 1:numel(fnames)
                    fn = fnames{j};
                    val = raw.(fn);
                    if isfloat(val) && ~strcmp(fn, 'areas')
                        area_data.(fn) = reshape(double(val), 1, []);
                    end
                end
            end
        end
    end
    
    if isfield(area_data, name)
        area = area_data.(name);
    else
        warning('lt_get_area:MissingMat', ...
            'Could not find "%s" in bs_origvowels.mat / LeTalkerTrachea.mat. Using uniform fallback.', name);
        if strcmp(name, 'trach')
            area = ones(1, 32) * 2.5;
        else
            area = ones(1, 44) * 3.0;
        end
    end
end