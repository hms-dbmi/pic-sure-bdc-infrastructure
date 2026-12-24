-- AI Researcher lets a user who is not an admin use the AI assistant and the analysis workbench. It holds only ASSISTED_SEARCH
-- (V32), so it gives no access to data: a user's studies still come from their consents, which the login sets.
--
-- No user gets the role here. The Jenkins job Set AI Researcher adds and removes users. Login adds the baseline roles and never
-- removes any, so the role stays.
use auth;

INSERT INTO role (uuid, name, description)
SELECT
    UNHEX(REPLACE('7e0d3b52-94c6-4f1b-8a27-c15e6f0b9d48', '-', '')),
    'AI Researcher',
    'Allows a user to use the AI assistant and the analysis workbench'
WHERE NOT EXISTS (SELECT 1 FROM role WHERE name = 'AI Researcher');

INSERT INTO role_privilege (role_id, privilege_id)
SELECT role.uuid, privilege.uuid
FROM role
JOIN privilege ON privilege.name = 'ASSISTED_SEARCH'
WHERE role.name = 'AI Researcher'
AND NOT EXISTS (
    SELECT 1
    FROM role_privilege existing
    WHERE existing.role_id = role.uuid
      AND existing.privilege_id = privilege.uuid
);
