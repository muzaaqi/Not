CREATE TYPE "device_platform" AS ENUM('android');--> statement-breakpoint
CREATE TABLE "device_push_tokens" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"created_by" "actor" DEFAULT 'human'::"actor" NOT NULL,
	"created_by_user_id" text NOT NULL,
	"created_by_api_key_id" text,
	"created_by_label" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"version" integer DEFAULT 1 NOT NULL,
	"user_id" text NOT NULL,
	"token" text NOT NULL,
	"platform" "device_platform" DEFAULT 'android'::"device_platform" NOT NULL,
	"last_seen_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "device_push_tokens_token_non_empty" CHECK (length(trim("token")) > 0),
	CONSTRAINT "device_push_tokens_version_positive" CHECK ("version" >= 1)
);
--> statement-breakpoint
CREATE UNIQUE INDEX "device_push_tokens_active_token_uidx" ON "device_push_tokens" ("token") WHERE "deleted_at" IS NULL;--> statement-breakpoint
CREATE INDEX "device_push_tokens_user_active_idx" ON "device_push_tokens" ("user_id","deleted_at") WHERE "deleted_at" IS NULL;--> statement-breakpoint
ALTER TABLE "device_push_tokens" ADD CONSTRAINT "device_push_tokens_created_by_user_id_users_id_fkey" FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id");--> statement-breakpoint
ALTER TABLE "device_push_tokens" ADD CONSTRAINT "device_push_tokens_user_id_users_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id");