import type { components } from "./generated/api";

export type Health = components["schemas"]["Health"];
export type HealthState = "up" | "database_down" | "server_down";

export function isHealth(value: unknown): value is Health {
  if (typeof value !== "object" || value === null) {
    return false;
  }
  const health = value as Record<string, unknown>;
  return health.status === "ok" && health.database === "up";
}

async function pageIsReachable(): Promise<boolean> {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 1_000);
  try {
    const response = await fetch("/", {
      cache: "no-store",
      signal: controller.signal,
    });
    return response.ok;
  } catch {
    return false;
  } finally {
    clearTimeout(timeout);
  }
}

export async function getHealthState(signal: AbortSignal): Promise<HealthState> {
  try {
    const response = await fetch("/api/health", {
      cache: "no-store",
      signal,
    });
    if (response.status === 503) {
      return "database_down";
    }
    if (response.status !== 200) {
      return "server_down";
    }
    const body: unknown = await response.json();
    return isHealth(body) ? "up" : "server_down";
  } catch {
    if (signal.aborted && await pageIsReachable()) {
      return "database_down";
    }
    return "server_down";
  }
}
