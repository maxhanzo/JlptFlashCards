import { DurableObject } from "cloudflare:workers";

const CONTAINER_PORT = 8765;
const INACTIVITY_TIMEOUT_MS = 30 * 60 * 1000;
const READINESS_ATTEMPTS = 300;
const READINESS_DELAY_MS = 1000;
const HEALTH_PROBE_TIMEOUT_MS = 1000;
const RETRY_AFTER_SECONDS = 1;
const CONTAINER_NAME = "fujie-asr";

interface Env {
    FUJIE_CONTAINER: DurableObjectNamespace<FujieAsrContainer>;
    FUJIE_EDGE_TOKEN: string;
    FUJIE_HF_TOKEN: string;
    FUJIE_MODEL_ID: string;
    FUJIE_MODEL_REVISION: string;
}

export class FujieAsrContainer extends DurableObject<Env> {
    private starting: Promise<void> | undefined;
    private booting: Promise<void> | undefined;
    private monitoring: Promise<void> | undefined;

    constructor(ctx: DurableObjectState, env: Env) {
        super(ctx, env);
        if (ctx.container?.running) {
            void ctx.blockConcurrencyWhile(() =>
                ctx.container!.setInactivityTimeout(INACTIVITY_TIMEOUT_MS),
            );
            this.observeExit();
        }
    }

    async fetch(request: Request): Promise<Response> {
        if (request.method === "GET" && new URL(request.url).pathname === "/diagnostics/image") {
            return this.imageDiagnostics();
        }
        if (request.method === "GET" && new URL(request.url).pathname === "/health") {
            return this.healthCheck();
        }

        this.starting ??= this.startAndWaitForReady().finally(() => {
            this.starting = undefined;
        });
        await this.starting;

        const url = new URL(request.url);
        url.protocol = "http:";
        url.host = "container";
        const forwarded = new Request(url, request);
        forwarded.headers.delete("host");
        return this.ctx.container!.getTcpPort(CONTAINER_PORT).fetch(forwarded);
    }

    private async imageDiagnostics(): Promise<Response> {
        const container = this.ctx.container!;
        let runningImage: unknown = null;
        let inspectionStatus: "ok" | "empty" | "error" = "empty";

        try {
            const inspection = await container.inspect();
            if (inspection?.image) {
                runningImage = inspection.image;
                inspectionStatus = "ok";
            }
        } catch {
            inspectionStatus = "error";
        }

        return Response.json({
            configuredImage: container.images.base,
            running: container.running,
            runningImage,
            inspectionStatus,
        });
    }

    private async healthCheck(): Promise<Response> {
        const startedAt = Date.now();
        logEvent("container_startup_request", { elapsedMs: 0 });

        try {
            await this.ensureStarted();
        } catch {
            return unavailableResponse();
        }

        let response: Response;
        try {
            response = await this.probeHealth();
        } catch (error) {
            logError("container_first_probe_failure", {
                elapsedMs: Date.now() - startedAt,
                error: sanitizedError(error),
            });
            return unavailableResponse();
        }

        const elapsedMs = Date.now() - startedAt;
        if (response.ok) {
            logEvent("container_ready", { elapsedMs, status: response.status });
        } else {
            logEvent("container_health_pending", { elapsedMs, status: response.status });
        }
        return response;
    }

    private async startAndWaitForReady(): Promise<void> {
        await this.ensureStarted();
        const container = this.ctx.container!;
        const port = container.getTcpPort(CONTAINER_PORT);
        let lastError: unknown;
        for (let attempt = 0; attempt < READINESS_ATTEMPTS; attempt += 1) {
            try {
                const response = await port.fetch("http://container/health", {
                    signal: AbortSignal.timeout(1000),
                });
                await response.body?.cancel();
                if (response.ok) {
                    return;
                }
                lastError = new Error(`Health check returned ${response.status}`);
            } catch (error) {
                lastError = error;
            }
            await scheduler.wait(READINESS_DELAY_MS);
        }
        throw new Error("Fujie container did not become ready", { cause: lastError });
    }

    private async ensureStarted(): Promise<void> {
        if (!this.booting) {
            const startedAt = Date.now();
            this.booting = this.startContainer()
                .catch((error: unknown) => {
                    logError("container_startup_error", {
                        elapsedMs: Date.now() - startedAt,
                        error: sanitizedError(error),
                    });
                    throw error;
                })
                .finally(() => {
                    this.booting = undefined;
                });
        }
        return this.booting;
    }

    private async startContainer(): Promise<void> {
        const container = this.ctx.container!;
        if (!container.running) {
            container.start({
                image: container.images.base,
                instance: "standard-2",
                enableInternet: true,
                env: {
                    HF_TOKEN: this.env.FUJIE_HF_TOKEN,
                    FUJIE_MODEL_ID: this.env.FUJIE_MODEL_ID,
                    FUJIE_MODEL_REVISION: this.env.FUJIE_MODEL_REVISION,
                    FUJIE_MODEL_CACHE: "/models/huggingface/hub",
                },
            });
        }
        const configuredImage = container.images.base;
        let runningImage: string | undefined;
        try {
            runningImage = (await container.inspect())?.image;
        } catch {
            // Diagnostics must not prevent container startup.
        }
        console.log(JSON.stringify({
            configuredImage,
            runningImage,
            running: container.running,
        }));
        this.observeExit();
        await container.setInactivityTimeout(INACTIVITY_TIMEOUT_MS);
    }

    private async probeHealth(): Promise<Response> {
        return this.ctx.container!
            .getTcpPort(CONTAINER_PORT)
            .fetch("http://container/health", {
                signal: AbortSignal.timeout(HEALTH_PROBE_TIMEOUT_MS),
            });
    }

    private observeExit(): void {
        if (this.monitoring) return;
        this.monitoring = this.ctx.container!
            .monitor()
            .then(() => {
                logEvent("container_exit", { status: "success" });
            })
            .catch((error: unknown) => {
                logError("container_exit", {
                    status: "error",
                    error: sanitizedError(error),
                });
            })
            .finally(() => {
                this.monitoring = undefined;
            });
        this.ctx.waitUntil(this.monitoring);
    }
}

function logEvent(event: string, fields: Record<string, unknown> = {}): void {
    console.log(JSON.stringify({
        timestamp: new Date().toISOString(),
        event,
        ...fields,
    }));
}

function logError(event: string, fields: Record<string, unknown> = {}): void {
    console.error(JSON.stringify({
        timestamp: new Date().toISOString(),
        event,
        ...fields,
    }));
}

function unavailableResponse(): Response {
    return new Response("Fujie container is starting", {
        status: 503,
        headers: {
            "Retry-After": String(RETRY_AFTER_SECONDS),
        },
    });
}

function sanitizedError(error: unknown): string {
    const message = error instanceof Error ? error.message : String(error);
    return message
        .replace(/Bearer\s+\S+/gi, "Bearer [redacted]")
        .replace(/[\r\n]+/g, " ")
        .slice(0, 240);
}

function authorized(request: Request, env: Env): boolean {
    const header = request.headers.get("authorization");
    return header === `Bearer ${env.FUJIE_EDGE_TOKEN}`;
}

export default {
    async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
        if (!authorized(request, env)) {
            return new Response("Unauthorized", { status: 401 });
        }

        const container = env.FUJIE_CONTAINER.getByName(CONTAINER_NAME);
        return container.fetch(request);
    },
} satisfies ExportedHandler<Env>;
