import { describe, expect, it, vi } from "vitest";
import { getHealthState, isHealth } from "../src/health";

describe("health status", () => {
  it("recognizes the contract success response", () => {
    expect(isHealth({ status: "ok", database: "up" })).toBe(true);
    expect(isHealth({ status: "ok", database: "down" })).toBe(false);
  });

  it("distinguishes database and server failures", async () => {
    const controller = new AbortController();
    const fetchMock = vi.fn()
      .mockResolvedValueOnce(new Response(null, { status: 503 }))
      .mockRejectedValueOnce(new TypeError("connection refused"));
    vi.stubGlobal("fetch", fetchMock);

    await expect(getHealthState(controller.signal)).resolves.toBe("database_down");
    await expect(getHealthState(controller.signal)).resolves.toBe("server_down");
    vi.unstubAllGlobals();
  });

  it("uses page reachability when the health request times out", async () => {
    const controller = new AbortController();
    const fetchMock = vi.fn()
      .mockImplementationOnce(() => {
        controller.abort();
        return Promise.reject(new DOMException("Aborted", "AbortError"));
      })
      .mockResolvedValueOnce(new Response("ok", { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);

    await expect(getHealthState(controller.signal)).resolves.toBe("database_down");
    vi.unstubAllGlobals();
  });
});
