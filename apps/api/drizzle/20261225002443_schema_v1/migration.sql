CREATE TYPE "actor" AS ENUM('human', 'agent');--> statement-breakpoint
CREATE TYPE "member_role" AS ENUM('owner', 'editor', 'viewer');--> statement-breakpoint
CREATE TYPE "task_status" AS ENUM('todo', 'doing', 'done');--> statement-breakpoint
CREATE TABLE "accounts" (
	"id" text PRIMARY KEY,
	"account_id" text NOT NULL,
	"provider_id" text NOT NULL,
	"user_id" text NOT NULL,
	"access_token" text,
	"refresh_token" text,
	"id_token" text,
	"access_token_expires_at" timestamp with time zone,
	"refresh_token_expires_at" timestamp with time zone,
	"scope" text,
	"password" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
CREATE TABLE "apikeys" (
	"id" text PRIMARY KEY,
	"config_id" text DEFAULT 'default' NOT NULL,
	"name" text,
	"start" text,
	"reference_id" text NOT NULL,
	"prefix" text,
	"key" text NOT NULL,
	"refill_interval" integer,
	"refill_amount" integer,
	"last_refill_at" timestamp with time zone,
	"enabled" boolean DEFAULT true,
	"rate_limit_enabled" boolean DEFAULT true,
	"rate_limit_time_window" integer DEFAULT 86400000,
	"rate_limit_max" integer DEFAULT 10,
	"request_count" integer DEFAULT 0,
	"remaining" integer,
	"last_request" timestamp with time zone,
	"expires_at" timestamp with time zone,
	"created_at" timestamp with time zone NOT NULL,
	"updated_at" timestamp with time zone NOT NULL,
	"permissions" text,
	"metadata" text
);
--> statement-breakpoint
CREATE TABLE "sessions" (
	"id" text PRIMARY KEY,
	"expires_at" timestamp with time zone NOT NULL,
	"token" text NOT NULL UNIQUE,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone NOT NULL,
	"ip_address" text,
	"user_agent" text,
	"user_id" text NOT NULL
);
--> statement-breakpoint
CREATE TABLE "users" (
	"id" text PRIMARY KEY,
	"name" text NOT NULL,
	"email" text NOT NULL UNIQUE,
	"email_verified" boolean DEFAULT false NOT NULL,
	"image" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "verifications" (
	"id" text PRIMARY KEY,
	"identifier" text NOT NULL,
	"value" text NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "task_note_links" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"created_by" "actor" DEFAULT 'human'::"actor" NOT NULL,
	"created_by_user_id" text NOT NULL,
	"created_by_api_key_id" text,
	"created_by_label" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"project_id" uuid NOT NULL,
	"task_id" uuid NOT NULL,
	"note_id" uuid NOT NULL,
	CONSTRAINT "task_note_links_version_positive" CHECK ("version" >= 1)
);
--> statement-breakpoint
CREATE TABLE "notes" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"created_by" "actor" DEFAULT 'human'::"actor" NOT NULL,
	"created_by_user_id" text NOT NULL,
	"created_by_api_key_id" text,
	"created_by_label" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"project_id" uuid NOT NULL,
	"title" text NOT NULL,
	"body_markdown" text DEFAULT '' NOT NULL,
	"pinned_at" timestamp with time zone,
	CONSTRAINT "notes_id_project_unique" UNIQUE("id","project_id"),
	CONSTRAINT "notes_title_non_empty" CHECK (length(trim("title")) > 0),
	CONSTRAINT "notes_version_positive" CHECK ("version" >= 1)
);
--> statement-breakpoint
CREATE TABLE "project_members" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"created_by" "actor" DEFAULT 'human'::"actor" NOT NULL,
	"created_by_user_id" text NOT NULL,
	"created_by_api_key_id" text,
	"created_by_label" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"project_id" uuid NOT NULL,
	"user_id" text NOT NULL,
	"role" "member_role" DEFAULT 'owner'::"member_role" NOT NULL,
	CONSTRAINT "project_members_version_positive" CHECK ("version" >= 1)
);
--> statement-breakpoint
CREATE TABLE "projects" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"created_by" "actor" DEFAULT 'human'::"actor" NOT NULL,
	"created_by_user_id" text NOT NULL,
	"created_by_api_key_id" text,
	"created_by_label" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"name" text NOT NULL,
	"icon" text,
	"is_inbox" boolean DEFAULT false NOT NULL,
	"pinned_at" timestamp with time zone,
	"archived_at" timestamp with time zone,
	CONSTRAINT "projects_name_non_empty" CHECK (length(trim("name")) > 0),
	CONSTRAINT "projects_version_positive" CHECK ("version" >= 1)
);
--> statement-breakpoint
CREATE TABLE "note_revisions" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"note_id" uuid NOT NULL,
	"revision_number" integer NOT NULL,
	"title" text NOT NULL,
	"body_markdown" text NOT NULL,
	"created_by" "actor" DEFAULT 'human'::"actor" NOT NULL,
	"created_by_user_id" text NOT NULL,
	"created_by_api_key_id" text,
	"created_by_label" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "note_revisions_number_positive" CHECK ("revision_number" >= 1)
);
--> statement-breakpoint
CREATE TABLE "tasks" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"created_by" "actor" DEFAULT 'human'::"actor" NOT NULL,
	"created_by_user_id" text NOT NULL,
	"created_by_api_key_id" text,
	"created_by_label" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"project_id" uuid NOT NULL,
	"parent_id" uuid,
	"title" text NOT NULL,
	"status" "task_status" DEFAULT 'todo'::"task_status" NOT NULL,
	"description" text DEFAULT '' NOT NULL,
	"position" integer DEFAULT 0 NOT NULL,
	CONSTRAINT "tasks_id_project_unique" UNIQUE("id","project_id"),
	CONSTRAINT "tasks_no_self_parent" CHECK ("parent_id" IS DISTINCT FROM "id"),
	CONSTRAINT "tasks_title_non_empty" CHECK (length(trim("title")) > 0),
	CONSTRAINT "tasks_position_non_negative" CHECK ("position" >= 0),
	CONSTRAINT "tasks_version_positive" CHECK ("version" >= 1)
);
--> statement-breakpoint
CREATE INDEX "accounts_user_id_idx" ON "accounts" ("user_id");--> statement-breakpoint
CREATE INDEX "apikeys_config_id_idx" ON "apikeys" ("config_id");--> statement-breakpoint
CREATE INDEX "apikeys_reference_id_idx" ON "apikeys" ("reference_id");--> statement-breakpoint
CREATE INDEX "apikeys_key_idx" ON "apikeys" ("key");--> statement-breakpoint
CREATE INDEX "sessions_user_id_idx" ON "sessions" ("user_id");--> statement-breakpoint
CREATE INDEX "verifications_identifier_idx" ON "verifications" ("identifier");--> statement-breakpoint
CREATE UNIQUE INDEX "task_note_links_active_unique" ON "task_note_links" ("task_id","note_id") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE INDEX "task_note_links_note_idx" ON "task_note_links" ("note_id") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE INDEX "task_note_links_project_idx" ON "task_note_links" ("project_id") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE INDEX "notes_project_recent_idx" ON "notes" ("project_id","updated_at") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE INDEX "notes_global_recent_idx" ON "notes" ("updated_at") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE UNIQUE INDEX "project_members_active_unique" ON "project_members" ("project_id","user_id") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE INDEX "project_members_user_idx" ON "project_members" ("user_id") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE UNIQUE INDEX "projects_one_inbox_per_user" ON "projects" ("created_by_user_id") WHERE "is_inbox" AND "deleted_at" IS NULL;--> statement-breakpoint
CREATE UNIQUE INDEX "note_revisions_note_rev_unique" ON "note_revisions" ("note_id","revision_number");--> statement-breakpoint
CREATE INDEX "note_revisions_note_created_idx" ON "note_revisions" ("note_id","created_at");--> statement-breakpoint
CREATE INDEX "tasks_board_idx" ON "tasks" ("project_id","status","position") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE INDEX "tasks_parent_idx" ON "tasks" ("parent_id") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE INDEX "tasks_active_idx" ON "tasks" ("project_id","updated_at") WHERE "status" = 'doing' AND "deleted_at" IS NULL;--> statement-breakpoint
ALTER TABLE "accounts" ADD CONSTRAINT "accounts_user_id_users_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE;--> statement-breakpoint
ALTER TABLE "sessions" ADD CONSTRAINT "sessions_user_id_users_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE;--> statement-breakpoint
ALTER TABLE "task_note_links" ADD CONSTRAINT "task_note_links_created_by_user_id_users_id_fkey" FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id");--> statement-breakpoint
ALTER TABLE "task_note_links" ADD CONSTRAINT "task_note_links_project_id_projects_id_fkey" FOREIGN KEY ("project_id") REFERENCES "projects"("id");--> statement-breakpoint
ALTER TABLE "task_note_links" ADD CONSTRAINT "task_note_links_task_id_tasks_id_fkey" FOREIGN KEY ("task_id") REFERENCES "tasks"("id");--> statement-breakpoint
ALTER TABLE "task_note_links" ADD CONSTRAINT "task_note_links_note_id_notes_id_fkey" FOREIGN KEY ("note_id") REFERENCES "notes"("id");--> statement-breakpoint
ALTER TABLE "notes" ADD CONSTRAINT "notes_created_by_user_id_users_id_fkey" FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id");--> statement-breakpoint
ALTER TABLE "notes" ADD CONSTRAINT "notes_project_id_projects_id_fkey" FOREIGN KEY ("project_id") REFERENCES "projects"("id");--> statement-breakpoint
ALTER TABLE "project_members" ADD CONSTRAINT "project_members_created_by_user_id_users_id_fkey" FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id");--> statement-breakpoint
ALTER TABLE "project_members" ADD CONSTRAINT "project_members_project_id_projects_id_fkey" FOREIGN KEY ("project_id") REFERENCES "projects"("id");--> statement-breakpoint
ALTER TABLE "project_members" ADD CONSTRAINT "project_members_user_id_users_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id");--> statement-breakpoint
ALTER TABLE "projects" ADD CONSTRAINT "projects_created_by_user_id_users_id_fkey" FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id");--> statement-breakpoint
ALTER TABLE "note_revisions" ADD CONSTRAINT "note_revisions_note_id_notes_id_fkey" FOREIGN KEY ("note_id") REFERENCES "notes"("id");--> statement-breakpoint
ALTER TABLE "note_revisions" ADD CONSTRAINT "note_revisions_created_by_user_id_users_id_fkey" FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id");--> statement-breakpoint
ALTER TABLE "tasks" ADD CONSTRAINT "tasks_created_by_user_id_users_id_fkey" FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id");--> statement-breakpoint
ALTER TABLE "tasks" ADD CONSTRAINT "tasks_project_id_projects_id_fkey" FOREIGN KEY ("project_id") REFERENCES "projects"("id");--> statement-breakpoint
ALTER TABLE "tasks" ADD CONSTRAINT "tasks_parent_same_project_fkey" FOREIGN KEY ("parent_id","project_id") REFERENCES "tasks"("id","project_id") ON UPDATE CASCADE;