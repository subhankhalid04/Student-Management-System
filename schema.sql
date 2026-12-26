-- =====================================================================
-- Student Management System (SMS) - PostgreSQL schema
-- Ref: SMS-PROP-2026-v1.0
-- Modules: Identity, Students, Academics, Enrollment, Attendance,
--          Grading, Finance, Notifications, Audit
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ---------- Identity & Access ----------
CREATE TABLE roles (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(50) UNIQUE NOT NULL,
    description TEXT
);

CREATE TABLE users (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email         VARCHAR(255) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    full_name     VARCHAR(150) NOT NULL,
    role_id       INT NOT NULL REFERENCES roles(id),
    is_active     BOOLEAN NOT NULL DEFAULT TRUE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------- Students ----------
CREATE TABLE students (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    student_number VARCHAR(30) UNIQUE NOT NULL,
    user_id        UUID UNIQUE REFERENCES users(id),
    first_name     VARCHAR(80) NOT NULL,
    last_name      VARCHAR(80) NOT NULL,
    date_of_birth  DATE,
    gender         VARCHAR(15),
    phone          VARCHAR(30),
    address        TEXT,
    status         VARCHAR(20) NOT NULL DEFAULT 'active'
                   CHECK (status IN ('applicant','active','suspended','graduated','withdrawn')),
    admitted_on    DATE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE guardians (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id      UUID UNIQUE REFERENCES users(id),
    full_name    VARCHAR(150) NOT NULL,
    phone        VARCHAR(30),
    email        VARCHAR(255)
);

CREATE TABLE student_guardians (
    student_id   UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    guardian_id  UUID NOT NULL REFERENCES guardians(id) ON DELETE CASCADE,
    relationship VARCHAR(40),
    PRIMARY KEY (student_id, guardian_id)
);

CREATE TABLE student_documents (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    student_id  UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    doc_type    VARCHAR(60) NOT NULL,
    file_url    TEXT NOT NULL,
    uploaded_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE student_status_history (
    id          BIGSERIAL PRIMARY KEY,
    student_id  UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    old_status  VARCHAR(20),
    new_status  VARCHAR(20) NOT NULL,
    changed_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    changed_by  UUID REFERENCES users(id)
);

-- ---------- Academics ----------
CREATE TABLE programs (
    id        SERIAL PRIMARY KEY,
    code      VARCHAR(20) UNIQUE NOT NULL,
    name      VARCHAR(150) NOT NULL,
    duration_terms INT
);

CREATE TABLE terms (
    id         SERIAL PRIMARY KEY,
    name       VARCHAR(60) NOT NULL,
    start_date DATE NOT NULL,
    end_date   DATE NOT NULL,
    is_current BOOLEAN NOT NULL DEFAULT FALSE,
    CHECK (end_date > start_date)
);

CREATE TABLE courses (
    id          SERIAL PRIMARY KEY,
    program_id  INT REFERENCES programs(id),
    code        VARCHAR(20) UNIQUE NOT NULL,
    title       VARCHAR(150) NOT NULL,
    credits     NUMERIC(3,1) NOT NULL DEFAULT 3.0
);

CREATE TABLE course_prerequisites (
    course_id        INT NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
    prerequisite_id  INT NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
    PRIMARY KEY (course_id, prerequisite_id),
    CHECK (course_id <> prerequisite_id)
);

CREATE TABLE sections (
    id          SERIAL PRIMARY KEY,
    course_id   INT NOT NULL REFERENCES courses(id),
    term_id     INT NOT NULL REFERENCES terms(id),
    faculty_id  UUID REFERENCES users(id),
    section_code VARCHAR(10) NOT NULL,
    capacity    INT NOT NULL DEFAULT 40,
    room        VARCHAR(40),
    schedule    VARCHAR(120),
    UNIQUE (course_id, term_id, section_code)
);

-- ---------- Enrollment ----------
CREATE TABLE enrollments (
    id          BIGSERIAL PRIMARY KEY,
    student_id  UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    section_id  INT NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    status      VARCHAR(15) NOT NULL DEFAULT 'enrolled'
                CHECK (status IN ('enrolled','waitlisted','dropped','completed')),
    enrolled_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (student_id, section_id)
);

-- ---------- Attendance ----------
CREATE TABLE attendance_sessions (
    id           BIGSERIAL PRIMARY KEY,
    section_id   INT NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    session_date DATE NOT NULL,
    topic        VARCHAR(200),
    UNIQUE (section_id, session_date)
);

CREATE TABLE attendance_records (
    id          BIGSERIAL PRIMARY KEY,
    session_id  BIGINT NOT NULL REFERENCES attendance_sessions(id) ON DELETE CASCADE,
    student_id  UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    status      VARCHAR(10) NOT NULL CHECK (status IN ('present','absent','late','excused')),
    marked_by   UUID REFERENCES users(id),
    marked_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (session_id, student_id)
);

-- ---------- Grading ----------
CREATE TABLE assessments (
    id          SERIAL PRIMARY KEY,
    section_id  INT NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    title       VARCHAR(120) NOT NULL,
    weight      NUMERIC(5,2) NOT NULL CHECK (weight > 0 AND weight <= 100),
    max_score   NUMERIC(6,2) NOT NULL DEFAULT 100
);

CREATE TABLE grades (
    id            BIGSERIAL PRIMARY KEY,
    assessment_id INT NOT NULL REFERENCES assessments(id) ON DELETE CASCADE,
    student_id    UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    score         NUMERIC(6,2) NOT NULL,
    graded_by     UUID REFERENCES users(id),
    graded_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (assessment_id, student_id)
);

CREATE TABLE results (
    id           BIGSERIAL PRIMARY KEY,
    enrollment_id BIGINT UNIQUE NOT NULL REFERENCES enrollments(id) ON DELETE CASCADE,
    final_score  NUMERIC(5,2),
    letter_grade VARCHAR(3),
    grade_points NUMERIC(3,2),
    published    BOOLEAN NOT NULL DEFAULT FALSE,
    published_at TIMESTAMPTZ
);

-- ---------- Finance ----------
CREATE TABLE fee_plans (
    id          SERIAL PRIMARY KEY,
    program_id  INT REFERENCES programs(id),
    name        VARCHAR(120) NOT NULL,
    amount      NUMERIC(12,2) NOT NULL CHECK (amount >= 0)
);

CREATE TABLE invoices (
    id          BIGSERIAL PRIMARY KEY,
    student_id  UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    term_id     INT REFERENCES terms(id),
    fee_plan_id INT REFERENCES fee_plans(id),
    amount      NUMERIC(12,2) NOT NULL CHECK (amount >= 0),
    concession  NUMERIC(12,2) NOT NULL DEFAULT 0,
    due_date    DATE NOT NULL,
    status      VARCHAR(10) NOT NULL DEFAULT 'unpaid'
                CHECK (status IN ('unpaid','partial','paid','cancelled')),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE payments (
    id          BIGSERIAL PRIMARY KEY,
    invoice_id  BIGINT NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
    amount      NUMERIC(12,2) NOT NULL CHECK (amount > 0),
    method      VARCHAR(30),
    reference   VARCHAR(80),
    paid_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    recorded_by UUID REFERENCES users(id)
);

-- ---------- Notifications ----------
CREATE TABLE notifications (
    id         BIGSERIAL PRIMARY KEY,
    user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    channel    VARCHAR(10) NOT NULL CHECK (channel IN ('email','sms','in_app')),
    subject    VARCHAR(200),
    body       TEXT NOT NULL,
    status     VARCHAR(10) NOT NULL DEFAULT 'pending'
               CHECK (status IN ('pending','sent','failed')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------- Audit log ----------
CREATE TABLE audit_log (
    id         BIGSERIAL PRIMARY KEY,
    user_id    UUID REFERENCES users(id),
    action     VARCHAR(10) NOT NULL CHECK (action IN ('create','update','delete')),
    table_name VARCHAR(60) NOT NULL,
    record_id  TEXT,
    old_data   JSONB,
    new_data   JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Audit log is append-only
CREATE OR REPLACE FUNCTION audit_log_immutable() RETURNS trigger AS $$
BEGIN
    RAISE EXCEPTION 'audit_log is immutable';
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_audit_log_no_update
BEFORE UPDATE OR DELETE ON audit_log
FOR EACH ROW EXECUTE FUNCTION audit_log_immutable();

-- ---------- Indexes ----------
CREATE INDEX idx_students_status      ON students(status);
CREATE INDEX idx_enrollments_student  ON enrollments(student_id);
CREATE INDEX idx_enrollments_section  ON enrollments(section_id);
CREATE INDEX idx_att_records_student  ON attendance_records(student_id);
CREATE INDEX idx_grades_student       ON grades(student_id);
CREATE INDEX idx_invoices_student     ON invoices(student_id);
CREATE INDEX idx_payments_invoice     ON payments(invoice_id);
CREATE INDEX idx_audit_table_record   ON audit_log(table_name, record_id);
CREATE INDEX idx_notifications_user   ON notifications(user_id, status);
