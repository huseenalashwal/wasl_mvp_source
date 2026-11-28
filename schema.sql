-- WASL initial relational schema (PostgreSQL)
-- Production note: use migrations, least-privilege roles, backups and audit logging.
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE users (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 full_name VARCHAR(150) NOT NULL,
 email VARCHAR(254) UNIQUE,
 phone VARCHAR(25) NOT NULL UNIQUE,
 password_hash TEXT NOT NULL,
 preferred_language VARCHAR(2) NOT NULL DEFAULT 'ar' CHECK (preferred_language IN ('ar','en')),
 is_active BOOLEAN NOT NULL DEFAULT TRUE,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE companies (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 legal_name VARCHAR(200) NOT NULL,
 display_name VARCHAR(200),
 company_type VARCHAR(20) NOT NULL CHECK (company_type IN ('customer','provider','both')),
 cr_number VARCHAR(30),
 vat_number VARCHAR(30),
 city VARCHAR(100) NOT NULL DEFAULT 'Jeddah',
 address TEXT,
 verification_status VARCHAR(20) NOT NULL DEFAULT 'pending'
   CHECK (verification_status IN ('pending','under_review','verified','rejected','suspended')),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE company_users (
 company_id UUID NOT NULL REFERENCES companies(id),
 user_id UUID NOT NULL REFERENCES users(id),
 role VARCHAR(30) NOT NULL DEFAULT 'member',
 PRIMARY KEY(company_id,user_id)
);

CREATE TABLE company_documents (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 company_id UUID NOT NULL REFERENCES companies(id),
 document_type VARCHAR(50) NOT NULL,
 storage_key TEXT NOT NULL,
 expiry_date DATE,
 review_status VARCHAR(20) NOT NULL DEFAULT 'pending',
 reviewed_at TIMESTAMPTZ,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE service_categories (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 slug VARCHAR(80) NOT NULL UNIQUE,
 name_ar VARCHAR(150) NOT NULL,
 name_en VARCHAR(150) NOT NULL,
 commission_rate NUMERIC(5,2) NOT NULL DEFAULT 10 CHECK (commission_rate BETWEEN 0 AND 100),
 is_active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE provider_services (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 provider_company_id UUID NOT NULL REFERENCES companies(id),
 category_id UUID NOT NULL REFERENCES service_categories(id),
 service_description TEXT,
 coverage_areas TEXT[],
 is_active BOOLEAN NOT NULL DEFAULT TRUE,
 UNIQUE(provider_company_id,category_id)
);

CREATE TABLE service_requests (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 request_number BIGINT GENERATED ALWAYS AS IDENTITY UNIQUE,
 customer_company_id UUID REFERENCES companies(id),
 requester_user_id UUID NOT NULL REFERENCES users(id),
 category_id UUID NOT NULL REFERENCES service_categories(id),
 title VARCHAR(200) NOT NULL,
 description TEXT NOT NULL,
 service_address TEXT NOT NULL,
 requested_start TIMESTAMPTZ,
 budget_min NUMERIC(14,2),
 budget_max NUMERIC(14,2),
 status VARCHAR(30) NOT NULL DEFAULT 'submitted'
  CHECK (status IN ('draft','submitted','quoting','awarded','in_progress','awaiting_acceptance','completed','cancelled','disputed')),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE quotations (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 request_id UUID NOT NULL REFERENCES service_requests(id),
 provider_company_id UUID NOT NULL REFERENCES companies(id),
 subtotal NUMERIC(14,2) NOT NULL CHECK (subtotal >= 0),
 vat_amount NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (vat_amount >= 0),
 total_amount NUMERIC(14,2) NOT NULL CHECK (total_amount >= 0),
 estimated_days INTEGER,
 scope_of_work TEXT NOT NULL,
 status VARCHAR(20) NOT NULL DEFAULT 'submitted'
  CHECK (status IN ('submitted','accepted','rejected','withdrawn','expired')),
 valid_until TIMESTAMPTZ,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE contracts (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 contract_number VARCHAR(40) NOT NULL UNIQUE,
 quotation_id UUID NOT NULL UNIQUE REFERENCES quotations(id),
 customer_company_id UUID REFERENCES companies(id),
 customer_user_id UUID NOT NULL REFERENCES users(id),
 provider_company_id UUID NOT NULL REFERENCES companies(id),
 service_subtotal NUMERIC(14,2) NOT NULL CHECK (service_subtotal >= 0),
 service_vat NUMERIC(14,2) NOT NULL DEFAULT 0,
 platform_fee_rate NUMERIC(5,2) NOT NULL CHECK (platform_fee_rate BETWEEN 0 AND 100),
 platform_fee_amount NUMERIC(14,2) NOT NULL CHECK (platform_fee_amount >= 0),
 platform_fee_vat NUMERIC(14,2) NOT NULL DEFAULT 0,
 total_due NUMERIC(14,2) NOT NULL CHECK (total_due >= 0),
 status VARCHAR(30) NOT NULL DEFAULT 'pending_signatures'
  CHECK (status IN ('draft','pending_signatures','active','in_progress','awaiting_acceptance','accepted','completed','cancelled','disputed')),
 customer_accepted_at TIMESTAMPTZ,
 provider_accepted_at TIMESTAMPTZ,
 customer_completion_confirmed_at TIMESTAMPTZ,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE contract_milestones (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 contract_id UUID NOT NULL REFERENCES contracts(id),
 sequence_no INTEGER NOT NULL,
 title VARCHAR(150) NOT NULL,
 amount NUMERIC(14,2) NOT NULL CHECK (amount >= 0),
 due_at TIMESTAMPTZ,
 status VARCHAR(20) NOT NULL DEFAULT 'pending'
  CHECK (status IN ('pending','due','paid','completed','cancelled')),
 UNIQUE(contract_id,sequence_no)
);

CREATE TABLE payment_transactions (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 contract_id UUID NOT NULL REFERENCES contracts(id),
 milestone_id UUID REFERENCES contract_milestones(id),
 gateway_name VARCHAR(80) NOT NULL,
 gateway_payment_id VARCHAR(180) UNIQUE,
 amount NUMERIC(14,2) NOT NULL CHECK (amount > 0),
 currency CHAR(3) NOT NULL DEFAULT 'SAR',
 status VARCHAR(25) NOT NULL DEFAULT 'created'
  CHECK (status IN ('created','pending','authorized','captured','failed','refunded','partially_refunded')),
 idempotency_key VARCHAR(120) NOT NULL UNIQUE,
 paid_at TIMESTAMPTZ,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE provider_settlements (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 contract_id UUID NOT NULL REFERENCES contracts(id),
 provider_company_id UUID NOT NULL REFERENCES companies(id),
 gateway_transfer_id VARCHAR(180) UNIQUE,
 gross_amount NUMERIC(14,2) NOT NULL CHECK (gross_amount >= 0),
 platform_fee NUMERIC(14,2) NOT NULL CHECK (platform_fee >= 0),
 net_amount NUMERIC(14,2) NOT NULL CHECK (net_amount >= 0),
 status VARCHAR(25) NOT NULL DEFAULT 'blocked'
  CHECK (status IN ('blocked','eligible','processing','paid','failed','reversed')),
 eligible_at TIMESTAMPTZ,
 paid_at TIMESTAMPTZ,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE reviews (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 contract_id UUID NOT NULL UNIQUE REFERENCES contracts(id),
 customer_company_id UUID REFERENCES companies(id),
 customer_user_id UUID NOT NULL REFERENCES users(id),
 provider_company_id UUID NOT NULL REFERENCES companies(id),
 rating SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
 comment TEXT,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE disputes (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 contract_id UUID NOT NULL REFERENCES contracts(id),
 opened_by UUID NOT NULL REFERENCES users(id),
 reason TEXT NOT NULL,
 status VARCHAR(20) NOT NULL DEFAULT 'open'
  CHECK (status IN ('open','under_review','resolved_customer','resolved_provider','closed')),
 resolution TEXT,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 resolved_at TIMESTAMPTZ
);

CREATE TABLE audit_logs (
 id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 actor_user_id UUID REFERENCES users(id),
 entity_type VARCHAR(80) NOT NULL,
 entity_id UUID,
 action VARCHAR(80) NOT NULL,
 metadata JSONB NOT NULL DEFAULT '{}',
 created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_requests_status_created ON service_requests(status,created_at DESC);
CREATE INDEX idx_quotes_request ON quotations(request_id,status);
CREATE INDEX idx_contracts_customer ON contracts(customer_company_id,created_at DESC);
CREATE INDEX idx_contracts_provider ON contracts(provider_company_id,created_at DESC);
CREATE INDEX idx_payments_contract ON payment_transactions(contract_id,status);
CREATE INDEX idx_settlements_status ON provider_settlements(status,eligible_at);

-- IMPORTANT:
-- Never mark a settlement paid from a browser request.
-- Verify signed payment-provider webhooks on the server.
-- Only create an eligible settlement after customer completion confirmation,
-- dispute-window checks and provider payment-provider compliance checks.
-- Store provider tokens/keys in a secrets manager, never in this database.
