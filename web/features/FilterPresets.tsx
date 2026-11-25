import { Button } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";
import { PRESET_FILTERS } from "@/constants/filters";
import { useGlobalConfigStore } from "@/stores/useGlobalConfigStore";

export const FilterPresets = () => {
  const setPresetFilter = useGlobalConfigStore(
    (state) => state.setPresetFilter,
  );

  const handleApplyPresetFilter = (value: string) => {
    setPresetFilter(value);
  };

  return (
    <Card>
      <CardContent className="grid grid-cols-2 gap-4">
        {PRESET_FILTERS.map((filter) => (
          <Button
            key={filter.value}
            className="w-full"
            variant="default"
            onClick={() => handleApplyPresetFilter(filter.value)}
          >
            {filter.label}
          </Button>
        ))}
      </CardContent>
      <CardContent className="">Preset strength...</CardContent>
    </Card>
  );
};
