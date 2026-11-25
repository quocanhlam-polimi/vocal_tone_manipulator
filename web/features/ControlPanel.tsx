import { Button } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";
import { Separator } from "@/components/ui/separator";
import { useGlobalConfigStore } from "@/stores/useGlobalConfigStore";

export const ControlPanel = () => {
  const { setWelcomeOpen } = useGlobalConfigStore((state) => state);

  const handleNewSession = () => {
    setWelcomeOpen(true);
  };

  return (
    <Card>
      <CardContent className="flex flex-row">
        <Button variant="link" onClick={handleNewSession}>
          New Session
        </Button>
        <Separator orientation="vertical" />
        <Button variant="link">Export</Button>
        <Separator orientation="vertical" />
        <Button variant="link">Save configuration</Button>
        <Separator orientation="vertical" />
        <Button variant="link">Load configuration</Button>
      </CardContent>
    </Card>
  );
};
