CREATE TYPE "agent_activity_action" AS ENUM('create_task', 'update_task', 'create_note', 'append_to_note', 'link_task_note');--> statement-breakpoint
CREATE TYPE "agent_activity_entity" AS ENUM('task', 'note', 'link');--> statement-breakpoint
CREATE TABLE "agent_activity_log" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"user_id" text NOT NULL,
	"api_key_id" text,
	"api_key_label" text,
	"project_id" uuid NOT NULL,
	"entity_type" "agent_activity_entity" NOT NULL,
	"entity_id" uuid NOT NULL,
	"action" "agent_activity_action" NOT NULL,
	"before_snapshot" jsonb,
	"after_snapshot" jsonb,
	"reverted_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "mcp_idempotency_keys" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"user_id" text NOT NULL,
	"api_key_id" text NOT NULL,
	"idempotency_key" text NOT NULL,
	"tool_name" text NOT NULL,
	"request_hash" text NOT NULL,
	"response_json" jsonb NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"expires_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
CREATE INDEX "agent_activity_user_created_idx" ON "agent_activity_log" ("user_id","created_at","id");--> statement-breakpoint
CREATE INDEX "agent_activity_project_created_idx" ON "agent_activity_log" ("project_id","created_at","id");--> statement-breakpoint
CREATE UNIQUE INDEX "mcp_idempotency_unique_idx" ON "mcp_idempotency_keys" ("user_id","api_key_id","tool_name","idempotency_key");--> statement-breakpoint
CREATE INDEX "mcp_idempotency_expires_idx" ON "mcp_idempotency_keys" ("expires_at");--> statement-breakpoint
ALTER TABLE "agent_activity_log" ADD CONSTRAINT "agent_activity_log_user_id_users_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id");--> statement-breakpoint
ALTER TABLE "agent_activity_log" ADD CONSTRAINT "agent_activity_log_project_id_projects_id_fkey" FOREIGN KEY ("project_id") REFERENCES "projects"("id");--> statement-breakpoint
ALTER TABLE "mcp_idempotency_keys" ADD CONSTRAINT "mcp_idempotency_keys_user_id_users_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id");