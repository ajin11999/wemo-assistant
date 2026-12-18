import { SegmentedControl, Stack } from '@mantine/core';
import { ActiveMachineBanner, PageHeader } from './components/UiHelpers';
import { IngestView } from './IngestView';
import { BatchIngest } from './BatchIngest';
import { BlobIngest } from './BlobIngest';
import { ColorIngestView } from './ColorIngestView';
import type { Machine } from './types';

export type ImportMode = 'single' | 'batch' | 'blob' | 'color';

export function ImportHub({
  machineId,
  machine,
  mode,
  onModeChange,
  onCommitted,
  onGoToBrowse,
}: {
  machineId: string;
  machine?: Machine;
  mode: ImportMode;
  onModeChange: (m: ImportMode) => void;
  onCommitted: () => void;
  onGoToBrowse: () => void;
}) {
  return (
    <Stack gap="md">
      <PageHeader
        title="Import Catalog"
        description="Add exploded-diagram pages, whole PDFs, offline blob bundles, or color suffix tables into the selected machine."
      />

      <ActiveMachineBanner
        machine={machine}
        purpose="Importing into"
        onCreateMachine={onGoToBrowse}
      />

      <SegmentedControl
        value={mode}
        onChange={(v) => onModeChange(v as ImportMode)}
        fullWidth
        data={[
          { value: 'single', label: 'Single Page Image' },
          { value: 'batch', label: 'Batch PDF' },
          { value: 'blob', label: 'Blob File (JSON)' },
          { value: 'color', label: 'Color Index' },
        ]}
      />

      {machineId && (
        <>
          {mode === 'single' && (
            <IngestView machineId={machineId} machine={machine} onCommitted={onCommitted} />
          )}
          {mode === 'batch' && (
            <BatchIngest machineId={machineId} machine={machine} onCommitted={onCommitted} />
          )}
          {mode === 'blob' && (
            <BlobIngest machineId={machineId} machine={machine} onCommitted={onCommitted} />
          )}
          {mode === 'color' && (
            <ColorIngestView machineId={machineId} machine={machine} onCommitted={onCommitted} />
          )}
        </>
      )}
    </Stack>
  );
}
