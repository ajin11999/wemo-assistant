import { useCallback, useEffect, useRef, useState } from 'react';
import {
  Alert,
  Badge,
  Button,
  Card,
  Group,
  PasswordInput,
  Select,
  SimpleGrid,
  Stack,
  Text,
  TextInput,
  ThemeIcon,
  Title,
} from '@mantine/core';
import {
  IconCheck,
  IconDeviceFloppy,
  IconDownload,
  IconKey,
  IconPlugConnected,
  IconRefresh,
  IconSparkles,
  IconUpload,
  IconX,
} from '@tabler/icons-react';
import { api, getToken, setToken } from './api';
import { ConfirmModal, PageHeader } from './components/UiHelpers';
import { notifyError, notifySuccess } from './notify';
import type { AiSettings } from './types';

function BackupRestoreCard() {
  const [restoring, setRestoring] = useState(false);
  const [downloading, setDownloading] = useState(false);
  const [pendingFile, setPendingFile] = useState<File | null>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);

  async function handleDownload() {
    setDownloading(true);
    try {
      const res = await fetch('/api/admin/backup', {
        headers: { Authorization: `Bearer ${getToken()}` },
      });
      if (!res.ok) {
        const text = await res.text();
        throw new Error(text || res.statusText);
      }
      const blob = await res.blob();
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      const cd = res.headers.get('Content-Disposition');
      let filename = `wemo-backup-${new Date().toISOString().slice(0, 10)}.json`;
      if (cd && cd.includes('filename=')) {
        filename = cd.split('filename=')[1].replace(/["']/g, '');
      }
      a.download = filename;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      URL.revokeObjectURL(url);
      notifySuccess('Backup downloaded', filename);
    } catch (e) {
      notifyError('Backup failed', e instanceof Error ? e.message : String(e));
    } finally {
      setDownloading(false);
    }
  }

  function onFilePicked(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    setPendingFile(file);
  }

  async function confirmRestore() {
    if (!pendingFile) return;
    setRestoring(true);
    try {
      const text = await pendingFile.text();
      const archive = JSON.parse(text);
      const res = await fetch('/api/admin/restore', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${getToken()}`,
        },
        body: JSON.stringify(archive),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data?.error || res.statusText);
      setPendingFile(null);
      notifySuccess(
        'Restore complete',
        `${data.rowCount ?? ''} catalog rows · ${data.imageCount ?? 0} images restored.`,
      );
    } catch (err) {
      notifyError('Restore failed', err instanceof Error ? err.message : String(err));
    } finally {
      setRestoring(false);
    }
  }

  return (
    <>
      <Card withBorder>
        <Stack gap="sm">
          <Group gap="xs">
            <ThemeIcon variant="light" size="sm">
              <IconDeviceFloppy size={14} />
            </ThemeIcon>
            <Title order={5}>Catalog Backup &amp; Restore</Title>
          </Group>
          <Text size="sm" c="dimmed">
            Download a complete snapshot of all catalog tables and diagram images as one JSON file. Restoring safely
            merges/upserts records by ID and never overwrites your AI keys.
          </Text>
          <Group>
            <Button leftSection={<IconDownload size={16} />} onClick={handleDownload} loading={downloading}>
              Download backup
            </Button>
            <Button
              variant="default"
              leftSection={<IconUpload size={16} />}
              loading={restoring}
              onClick={() => fileInputRef.current?.click()}
            >
              Restore from file…
            </Button>
            <input
              ref={fileInputRef}
              type="file"
              accept=".json,application/json"
              style={{ display: 'none' }}
              onChange={onFilePicked}
            />
          </Group>
        </Stack>
      </Card>

      <ConfirmModal
        opened={!!pendingFile}
        onClose={() => !restoring && setPendingFile(null)}
        title="Restore catalog backup?"
        confirmLabel="Restore backup"
        confirmColor="wemo"
        loading={restoring}
        onConfirm={() => void confirmRestore()}
        message={
          pendingFile ? (
            <>
              Restore from <strong>{pendingFile.name}</strong> ({(pendingFile.size / 1024 / 1024).toFixed(2)} MB)?
              Matching catalog rows and diagram images will be updated. Your AI keys and auth tokens are kept untouched.
            </>
          ) : null
        }
      />
    </>
  );
}

const PROVIDER_LABELS: Record<string, string> = {
  auto: 'Auto (use whichever key is configured)',
  anthropic: 'Anthropic (Claude)',
  deepseek: 'DeepSeek',
  stub: 'Stub (no key — test mode)',
};

function AiProviderCard({ authVersion }: { authVersion: number }) {
  const [ai, setAi] = useState<AiSettings | null>(null);
  const [loadErr, setLoadErr] = useState('');
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);

  const load = useCallback(async () => {
    setLoadErr('');
    setLoading(true);
    try {
      setAi(await api.getAiSettings());
    } catch (e) {
      setAi(null);
      setLoadErr(e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load, authVersion]);

  const visionModelInvalid =
    !!ai?.visionModel && !ai.visionModel.trim().toLowerCase().startsWith('claude');

  async function save() {
    if (!ai || visionModelInvalid) return;
    setSaving(true);
    try {
      const next = await api.saveAiSettings({
        chatProvider: ai.chatProvider,
        chatModel: ai.chatModel,
        visionModel: ai.visionModel,
        anthropicKey: ai.anthropicKey,
        deepseekKey: ai.deepseekKey,
      });
      setAi(next);
      notifySuccess('AI settings saved', 'Active immediately — no redeploy needed.');
    } catch (e) {
      notifyError('Could not save AI settings', e instanceof Error ? e.message : String(e));
    } finally {
      setSaving(false);
    }
  }

  return (
    <Card withBorder>
      <Stack gap="sm">
        <Group justify="space-between" align="center">
          <Group gap="xs">
            <ThemeIcon variant="light" size="sm">
              <IconSparkles size={14} />
            </ThemeIcon>
            <Title order={5}>AI Provider</Title>
          </Group>
          {ai && (
            <Group gap={6}>
              <Badge variant="light" color={ai.activeChatProvider ? 'green' : 'red'}>
                Chat: {ai.activeChatProvider ?? 'not configured'}
              </Badge>
              <Badge variant="light" color={ai.visionConfigured ? 'green' : 'red'}>
                Extraction: {ai.visionConfigured ? ai.visionModelEffective : 'needs Anthropic key'}
              </Badge>
            </Group>
          )}
        </Group>

        {loadErr ? (
          <Alert color="orange" variant="light" title="Connect admin token first">
            <Stack gap="xs">
              <Text size="sm">
                Save and verify your Admin Token to view or update AI provider settings. ({loadErr})
              </Text>
              <div>
                <Button size="xs" variant="light" leftSection={<IconRefresh size={14} />} onClick={load} loading={loading}>
                  Retry
                </Button>
              </div>
            </Stack>
          </Alert>
        ) : !ai ? (
          <Text size="sm" c="dimmed">
            Loading AI settings…
          </Text>
        ) : (
          <form
            autoComplete="off"
            onSubmit={(e) => {
              e.preventDefault();
              if (!visionModelInvalid) void save();
            }}
          >
            <Stack gap="sm">
              <Select
                label="Chat provider (clerk &amp; admin assistant)"
                data={Object.entries(PROVIDER_LABELS).map(([value, label]) => ({ value, label }))}
                value={ai.chatProvider in PROVIDER_LABELS ? ai.chatProvider : 'auto'}
                onChange={(v) => setAi({ ...ai, chatProvider: v ?? 'auto' })}
                allowDeselect={false}
              />
              <PasswordInput
                label="Anthropic API key"
                description="Used for PDF/image catalog extraction, and for chat when provider is Anthropic or Auto. Leave empty to fall back to the server secret."
                name="wemo-anthropic-api-key"
                autoComplete="new-password"
                spellCheck={false}
                data-1p-ignore="true"
                data-lpignore="true"
                data-bwignore="true"
                data-form-type="other"
                value={ai.anthropicKey}
                onChange={(e) => setAi({ ...ai, anthropicKey: e.currentTarget.value })}
              />
              <PasswordInput
                label="DeepSeek API key"
                description="Optional — used for chat when provider is DeepSeek or Auto."
                name="wemo-deepseek-api-key"
                autoComplete="new-password"
                spellCheck={false}
                data-1p-ignore="true"
                data-lpignore="true"
                data-bwignore="true"
                data-form-type="other"
                value={ai.deepseekKey}
                onChange={(e) => setAi({ ...ai, deepseekKey: e.currentTarget.value })}
              />
              <SimpleGrid cols={{ base: 1, sm: 2 }} spacing="sm">
                <TextInput
                  label="Chat model override"
                  description="Optional — leave blank for default."
                  placeholder="e.g. deepseek-chat"
                  autoComplete="off"
                  value={ai.chatModel}
                  onChange={(e) => setAi({ ...ai, chatModel: e.currentTarget.value })}
                />
                <TextInput
                  label="Extraction model (Anthropic)"
                  description="Must be a claude-* model; blank = default."
                  placeholder="default: claude-opus-4-8"
                  autoComplete="off"
                  value={ai.visionModel}
                  onChange={(e) => setAi({ ...ai, visionModel: e.currentTarget.value })}
                  error={visionModelInvalid ? 'Must start with "claude" — extraction only runs on Anthropic' : undefined}
                />
              </SimpleGrid>
              <Group justify="flex-end">
                <Button
                  type="submit"
                  leftSection={<IconDeviceFloppy size={16} />}
                  loading={saving}
                  disabled={visionModelInvalid}
                >
                  Save AI settings
                </Button>
              </Group>
            </Stack>
          </form>
        )}
      </Stack>
    </Card>
  );
}

export function SettingsView({
  authStatus,
  authVersion,
  onAuthChecked,
}: {
  authStatus: 'checking' | 'ok' | 'unauthenticated';
  authVersion: number;
  onAuthChecked: (ok: boolean) => void;
}) {
  const [token, setTok] = useState(getToken());
  const [testing, setTesting] = useState(false);

  async function saveAndVerify() {
    setToken(token.trim());
    setTok(token.trim());
    setTesting(true);
    try {
      await api.checkAuth();
      onAuthChecked(true);
      notifySuccess('Connected', 'Admin token saved and verified.');
    } catch (e) {
      onAuthChecked(false);
      notifyError('Connection failed', e instanceof Error ? e.message : String(e));
    } finally {
      setTesting(false);
    }
  }

  function clearToken() {
    setToken('');
    setTok('');
    onAuthChecked(false);
    notifySuccess('Token cleared', 'Browser signed out of write access.');
  }

  return (
    <Stack gap="md" maw={820}>
      <PageHeader
        title="Settings"
        description="Connect your admin token for write access, configure AI providers, and back up or restore the catalog."
      />

      <Card withBorder>
        <Stack gap="sm">
          <Group justify="space-between" align="center">
            <Group gap="xs">
              <ThemeIcon variant="light" size="sm">
                <IconKey size={14} />
              </ThemeIcon>
              <Title order={5}>Admin Connection</Title>
            </Group>
            {authStatus === 'ok' && (
              <Badge color="green" variant="light" leftSection={<IconCheck size={12} />}>
                Connected
              </Badge>
            )}
            {authStatus === 'unauthenticated' && (
              <Badge color="orange" variant="light" leftSection={<IconX size={12} />}>
                Not verified
              </Badge>
            )}
          </Group>

          <form
            autoComplete="off"
            onSubmit={(e) => {
              e.preventDefault();
              void saveAndVerify();
            }}
          >
            <Stack gap="sm">
              <PasswordInput
                label="Admin bearer token"
                description="Stored only in this browser. Local dev default: dev-admin-key"
                placeholder="Paste your ADMIN_TOKEN"
                name="wemo-admin-token"
                autoComplete="new-password"
                spellCheck={false}
                data-1p-ignore="true"
                data-lpignore="true"
                data-bwignore="true"
                data-form-type="other"
                value={token}
                onChange={(e) => setTok(e.currentTarget.value)}
              />

              <Group>
                <Button
                  type="submit"
                  leftSection={<IconPlugConnected size={16} />}
                  loading={testing}
                >
                  Save &amp; Verify Connection
                </Button>
                {token && (
                  <Button type="button" variant="subtle" color="gray" onClick={clearToken} disabled={testing}>
                    Clear token
                  </Button>
                )}
              </Group>
            </Stack>
          </form>
        </Stack>
      </Card>

      <AiProviderCard authVersion={authVersion} />
      <BackupRestoreCard />
    </Stack>
  );
}
