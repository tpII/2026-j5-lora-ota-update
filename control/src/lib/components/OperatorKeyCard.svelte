<script lang="ts">
  import { DEFAULT_OPERATOR_PUBLIC_KEY } from "$lib/image/image-signing.ts";
  import { operatorKeyDefinition } from "$lib/image/image-preparation.ts";
  import type { UpdateController } from "$lib/update/update-controller.svelte.ts";

  /** The loaded key has to match the operator key of the node chosen above. */
  let { update }: { update: UpdateController } = $props();

  const session = $derived(update.session);

  let problem = $state<string | null>(null);
  let busy = $state(false);
  let fileInput = $state<HTMLInputElement | null>(null);
  /** What the operator chose with the fold button; null leaves the card to its default. */
  let expandedChoice = $state<boolean | null>(null);

  const key = $derived(session.key);
  /**
   * Without a key the card always shows its buttons. With one it folds to a single line, except
   * after generating a pair: the private key to download exists only in this browser tab.
   */
  const expanded = $derived(key === null || (expandedChoice ?? session.keyOrigin === "generated"));
  const mismatch = $derived(update.operatorKeyMismatch);
  const originText = $derived(
    session.keyOrigin === "generated"
      ? "par generado en el panel"
      : session.keyOrigin === "default"
        ? "par incluido en el panel"
        : `archivo ${session.keyFileName ?? ""}`,
  );

  async function importFile(file: File): Promise<void> {
    busy = true;
    problem = null;
    try {
      problem = await session.importKey(await file.text(), file.name);
    } catch (error) {
      problem = `No se pudo leer el archivo: ${error instanceof Error ? error.message : String(error)}`;
    } finally {
      busy = false;
      if (fileInput !== null) {
        fileInput.value = "";
      }
    }
  }

  async function loadDefault(): Promise<void> {
    // The private key of a generated pair exists only in this tab.
    if (
      session.keyOrigin === "generated" &&
      !window.confirm("El par generado se reemplaza por el par por defecto. ¿Continuar?")
    ) {
      return;
    }
    busy = true;
    problem = null;
    try {
      await session.loadDefaultKey();
    } catch (error) {
      problem = `El navegador no pudo cargar el par por defecto: ${error instanceof Error ? error.message : String(error)}`;
    } finally {
      busy = false;
    }
  }

  async function generate(): Promise<void> {
    if (
      session.key !== null &&
      !window.confirm("La clave cargada se reemplaza por un par nuevo. ¿Continuar?")
    ) {
      return;
    }
    busy = true;
    problem = null;
    try {
      await session.generateKey();
    } catch (error) {
      problem = `El navegador no pudo generar el par: ${error instanceof Error ? error.message : String(error)}`;
    } finally {
      busy = false;
    }
  }

  function copy(text: string): void {
    void navigator.clipboard?.writeText(text);
  }
</script>

<div class="panel-card flex flex-col gap-3">
  <div class="flex flex-wrap items-center gap-x-3 gap-y-2">
    <h3 class="panel-section-title">Clave del operador</h3>
    {#if key !== null && !expanded}
      <span class="flex min-w-0 flex-1 flex-wrap items-center gap-2 text-sm">
        {#if key.isDefault}
          <span class="panel-badge bg-warn/10 text-warn">por defecto</span>
        {:else}
          <span class="panel-badge bg-ok/10 text-ok">propio</span>
        {/if}
        <code class="font-mono text-xs text-muted" title={key.publicKey}>{key.publicKey.slice(0, 16)}…</code>
        <span class="text-xs text-muted">{originText}</span>
      </span>
    {/if}
    {#if key !== null}
      <button
        type="button"
        class="panel-button ml-auto px-2 py-0.5 text-xs"
        aria-expanded={expanded}
        aria-controls="operator-key-detail"
        onclick={() => (expandedChoice = !expanded)}
      >
        {expanded ? "Plegar" : "Ver el detalle"}
      </button>
    {/if}
  </div>

  {#if mismatch !== null}
    <p class="panel-note">
      {mismatch.nodeKeyIsDefault
        ? `${mismatch.node} verifica con la clave pública por defecto y la clave cargada es otra: va a rechazar la firma.`
        : `${mismatch.node} verifica con una clave pública propia y la clave cargada es la del par por defecto: va a rechazar la firma.`}
    </p>
  {/if}

  {#if problem !== null}
    <p class="panel-error-text">{problem}</p>
  {/if}

  {#if expanded}
    <div id="operator-key-detail" class="flex flex-col gap-3">
      <p class="panel-hint">
        La clave privada Ed25519 queda solo en esta pestaña: al recargar el panel hay que volver a cargarla. El par
        por defecto (firmware/protocol/default_operator_key.pem) viene incluido en el panel y solo sirve para el
        banco, porque su clave privada es pública.
      </p>

      <div class="flex flex-wrap items-center gap-2">
        <input
          bind:this={fileInput}
          class="hidden"
          type="file"
          accept=".pem,application/x-pem-file,text/plain"
          onchange={(event) => {
            const file = event.currentTarget.files?.[0];
            if (file !== undefined) {
              void importFile(file);
            }
          }}
        />
        <button type="button" class="panel-button" disabled={busy} onclick={() => fileInput?.click()}>
          Cargar una clave privada (PEM)
        </button>
        {#if key === null || !key.isDefault}
          <button type="button" class="panel-button" disabled={busy} onclick={loadDefault}>
            Usar el par por defecto
          </button>
        {/if}
        <button type="button" class="panel-button" disabled={busy} onclick={generate}>Generar un par nuevo</button>
        {#if key !== null}
          <button type="button" class="panel-button panel-button-danger" disabled={busy} onclick={() => session.forgetKey()}>
            Olvidar la clave
          </button>
        {/if}
      </div>

      {#if key === null}
        <p class="text-sm text-muted">Sin clave cargada.</p>
      {:else}
        <dl class="grid grid-cols-[auto_1fr] gap-x-3 gap-y-1 text-sm">
          <dt class="text-muted">Origen</dt>
          <dd>{originText}</dd>
          <dt class="text-muted">Clave pública</dt>
          <dd class="flex flex-wrap items-center gap-2">
            <code class="font-mono text-xs break-all">{key.publicKey}</code>
            <button type="button" class="panel-button px-2 py-0.5 text-xs" onclick={() => copy(key.publicKey)}>
              Copiar
            </button>
          </dd>
          <dt class="text-muted">Par</dt>
          <dd>
            {#if key.isDefault}
              <span class="panel-badge bg-warn/10 text-warn">por defecto</span>
              <span class="text-muted">coincide con {DEFAULT_OPERATOR_PUBLIC_KEY.slice(0, 8)}…, válido solo en el banco</span>
            {:else}
              <span class="panel-badge bg-ok/10 text-ok">propio</span>
              <span class="text-muted">
                no coincide con la clave por defecto: solo lo aceptan los nodos compilados con esta clave pública
              </span>
            {/if}
          </dd>
        </dl>
      {/if}

      {#if key !== null && session.keyOrigin === "generated"}
        <div class="flex flex-col gap-2 rounded-md border border-line p-3">
          <p class="text-sm">
            La clave privada del par nuevo existe solo en esta pestaña del navegador. Conviene descargarla y
            guardarla fuera del repositorio; para que los nodos acepten sus firmas, la clave pública se compila en
            el firmware con esta línea de firmware/build_opt.h:
          </p>
          <div class="flex flex-wrap items-center gap-2">
            <code class="rounded-md bg-raised px-2 py-1 font-mono text-xs break-all">
              {operatorKeyDefinition(key.publicKey)}
            </code>
            <button
              type="button"
              class="panel-button px-2 py-0.5 text-xs"
              onclick={() => copy(operatorKeyDefinition(key.publicKey))}
            >
              Copiar
            </button>
          </div>
          <div>
            <button type="button" class="panel-button panel-button-primary" onclick={() => session.downloadGeneratedKey()}>
              Descargar la clave privada
            </button>
          </div>
        </div>
      {/if}
    </div>
  {/if}
</div>
