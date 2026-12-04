import { readFileSync } from "node:fs";

export type Region = "us" | "eu";

export interface Config {
  discordToken: string;
  announceChannelId: string;
  releaseAnnounceChannelId: string;
  guildId?: string;
  region: Region;
  realmSlug?: string;
  blizzardClientId?: string;
  blizzardClientSecret?: string;
  githubRepo: string;
  /** Repos whose releases get announced (`owner/repo`). Distinct from `githubRepo`, which
   * anchors self-update; defaults to `[githubRepo]`. */
  watchedRepos: string[];
  githubToken?: string;
  dmfTimezone: string;
  /** Commit this build was made from, baked in via the GIT_SHA build arg. Absent = self-update disabled. */
  gitSha?: string;
  /** Branch self-update measures staleness against. Must exist on `githubRepo`. */
  botBranch: string;
  autoUpdate: boolean;
  /** Discord user IDs allowed to run /update. Empty = nobody. */
  adminUserIds: string[];
  reportRoleId?: string;
  commandPrefix: string;
}

/** `/report` project token → GitHub `owner/repo`. The slash-command choices are built from
 * these keys, so an unrecognized project token can't reach the handler. */
export const REPORT_PROJECTS: Record<string, string> = {
  wow: "nazumods/wow",
  abm: "roshne/ActionBarMaster",
};

/** The GitHub repo a `/report` project token maps to, or undefined if unknown. */
export function repoForProject(project: string): string | undefined {
  return REPORT_PROJECTS[project];
}

type Env = Record<string, string | undefined>;

/** Env vars that carry secrets and so may be supplied as a file instead (see {@link withSecretFiles}). */
export const SECRET_VARS = ["DISCORD_TOKEN", "BLIZZARD_CLIENT_SECRET", "GITHUB_TOKEN"] as const;

/**
 * Resolve the `<VAR>_FILE` convention (#1142): when `<VAR>_FILE` names a file, its trimmed
 * contents become `<VAR>`; otherwise the plain `<VAR>` is left alone, so local dev and tests keep
 * working with an ordinary `.env`. Keeps secrets out of the container environment, where
 * `docker inspect`, `/proc/<pid>/environ`, child processes and env dumps would expose them.
 *
 * A `_FILE` that is set but unreadable throws rather than falling back: silently using a stale
 * plain `<VAR>` beside a broken secret mount would hide a deployment mistake.
 */
export function withSecretFiles(
  env: Env,
  read: (path: string) => string = (p) => readFileSync(p, "utf8"),
): Env {
  const out: Env = { ...env };
  for (const name of SECRET_VARS) {
    const file = env[`${name}_FILE`];
    if (!file) continue;
    let text: string;
    try {
      text = read(file);
    } catch (err) {
      throw new Error(`${name}_FILE is set to "${file}" but it could not be read: ${(err as Error).message}`);
    }
    out[name] = text.trim();
  }
  return out;
}

export function resolveConfig(rawEnv: Env, read?: (path: string) => string): Config {
  const env = withSecretFiles(rawEnv, read);
  const required = (name: string): string => {
    const v = env[name];
    if (!v) throw new Error(`Missing required env var ${name} (see .env.example)`);
    return v;
  };

  const optional = (name: string): string | undefined => {
    const v = env[name];
    return v === "" ? undefined : v;
  };

  const list = (name: string): string[] => [
    ...new Set(
      (optional(name) ?? "")
        .split(",")
        .map((s) => s.trim())
        .filter(Boolean),
    ),
  ];

  const region = (optional("WOW_REGION") ?? "us") as Region;
  if (region !== "us" && region !== "eu") {
    throw new Error(`WOW_REGION must be "us" or "eu", got "${region}"`);
  }

  const announceChannelId = required("ANNOUNCE_CHANNEL_ID");

  const githubRepo = optional("GITHUB_REPO") ?? "nazumods/wow";
  // Repos whose releases get announced. Distinct from githubRepo (self-update's anchor);
  // an empty/unset WATCHED_REPOS falls back to just githubRepo, i.e. the prior behavior.
  const watchedRepos = list("WATCHED_REPOS");

  // Optional prefix for slash-command names, so a second (debug/staging) bot can run in the
  // same server without command collisions. Discord requires lowercase command names.
  const commandPrefix = optional("COMMAND_PREFIX") ?? "";
  if (commandPrefix && !/^[a-z0-9_-]{1,20}$/.test(commandPrefix)) {
    throw new Error(
      `COMMAND_PREFIX must be 1-20 chars of lowercase letters, numbers, "-" or "_" ` +
        `(Discord slash-command name rules), got "${commandPrefix}"`,
    );
  }

  const dmfTimezone =
    optional("DMF_TIMEZONE") ?? (region === "us" ? "America/Los_Angeles" : "Europe/Paris");
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: dmfTimezone });
  } catch {
    throw new Error(`DMF_TIMEZONE must be a valid IANA timezone (e.g. Europe/Paris), got "${dmfTimezone}"`);
  }

  return {
    discordToken: required("DISCORD_TOKEN"),
    announceChannelId,
    releaseAnnounceChannelId: optional("RELEASE_ANNOUNCE_CHANNEL_ID") ?? announceChannelId,
    guildId: optional("GUILD_ID"),
    region,
    realmSlug: optional("WOW_REALM"),
    blizzardClientId: optional("BLIZZARD_CLIENT_ID"),
    blizzardClientSecret: optional("BLIZZARD_CLIENT_SECRET"),
    githubRepo,
    watchedRepos: watchedRepos.length ? watchedRepos : [githubRepo],
    githubToken: optional("GITHUB_TOKEN"),
    dmfTimezone,
    gitSha: optional("GIT_SHA"),
    botBranch: optional("BOT_BRANCH") ?? "main",
    autoUpdate: optional("AUTO_UPDATE") === "true",
    adminUserIds: list("ADMIN_USER_IDS"),
    reportRoleId: optional("REPORT_ROLE_ID"),
    commandPrefix,
  };
}

export const config: Config = resolveConfig(process.env);
