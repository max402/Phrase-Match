import { execFile, spawn, type ChildProcess } from "node:child_process";
import { once } from "node:events";
import { readdirSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
const healthUrl = "http://127.0.0.1:8080/api/health";

function delay(milliseconds: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, milliseconds));
}

export class LocalServer {
  private child: ChildProcess | undefined;
  private output = "";

  async start(): Promise<void> {
    if (this.child !== undefined) {
      throw new Error("The local server is already running.");
    }
    const jar = readdirSync(path.join(root, "backend", "build", "libs"))
      .find((name) => name.endsWith(".jar") && !name.endsWith("-plain.jar") && !name.endsWith("-sources.jar"));
    if (jar === undefined) {
      throw new Error("The server jar is missing.");
    }
    const java = process.env.JAVA_HOME === undefined
      ? "java"
      : path.join(process.env.JAVA_HOME, "bin", "java");
    this.output = "";
    const child = spawn(java, ["-jar", path.join(root, "backend", "build", "libs", jar)], {
      cwd: root,
      env: {
        ...process.env,
        SPRING_DATASOURCE_URL: "jdbc:postgresql://127.0.0.1:5433/phrase_match",
        SPRING_DATASOURCE_USERNAME: "phrase_match",
      },
      stdio: ["ignore", "pipe", "pipe"],
    });
    this.child = child;
    child.stdout?.on("data", (chunk: Buffer) => {
      this.output += chunk.toString();
    });
    child.stderr?.on("data", (chunk: Buffer) => {
      this.output += chunk.toString();
    });
    child.on("error", () => {
      // The health wait reports a process that could not be started.
    });

    for (let attempt = 0; attempt < 60; attempt += 1) {
      try {
        const response = await fetch(healthUrl, { signal: AbortSignal.timeout(1_000) });
        if (response.ok) {
          return;
        }
      } catch {
        // The server may still be starting.
      }
      if (child.exitCode !== null || child.signalCode !== null) {
        throw new Error(`The local server stopped during startup.\n${this.output}`);
      }
      await delay(500);
    }
    throw new Error(`The local server did not become healthy.\n${this.output}`);
  }

  async stop(): Promise<void> {
    const child = this.child;
    if (child === undefined) {
      return;
    }
    this.child = undefined;
    if (child.exitCode !== null || child.signalCode !== null) {
      return;
    }
    const exited = once(child, "exit");
    child.kill("SIGINT");
    await Promise.race([exited, delay(5_000)]);
    if (child.exitCode === null && child.signalCode === null) {
      child.kill("SIGTERM");
      await exited;
    }
  }
}

export async function compose(arguments_: string[]): Promise<void> {
  await execFileAsync("docker", [
    "compose",
    "-f",
    path.join(root, "compose.yaml"),
    ...arguments_,
  ]);
}
