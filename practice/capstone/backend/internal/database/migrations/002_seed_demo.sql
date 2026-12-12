INSERT INTO work_orders (account_scope_id, id, title, site, status, position)
VALUES
    ('demo-account-a', 'WO-1042', 'Inspect rooftop HVAC', 'North Tower · Floor 18', 'assigned', 0),
    ('demo-account-a', 'WO-1043', 'Replace lobby sensor', 'West Campus · Main lobby', 'inProgress', 1),
    ('demo-account-b', 'WO-1042', 'Inspect rooftop HVAC', 'North Tower · Floor 18', 'assigned', 0),
    ('demo-account-b', 'WO-1043', 'Replace lobby sensor', 'West Campus · Main lobby', 'inProgress', 1)
ON CONFLICT (account_scope_id, id) DO NOTHING;

INSERT INTO checklist_items (account_scope_id, work_order_id, id, label, position)
VALUES
    ('demo-account-a', 'WO-1042', 'visual-inspection', 'Complete visual inspection', 0),
    ('demo-account-a', 'WO-1042', 'record-pressure', 'Record operating pressure', 1),
    ('demo-account-a', 'WO-1043', 'isolate-power', 'Confirm power is isolated', 0),
    ('demo-account-a', 'WO-1043', 'test-sensor', 'Test sensor response', 1),
    ('demo-account-b', 'WO-1042', 'visual-inspection', 'Complete visual inspection', 0),
    ('demo-account-b', 'WO-1042', 'record-pressure', 'Record operating pressure', 1),
    ('demo-account-b', 'WO-1043', 'isolate-power', 'Confirm power is isolated', 0),
    ('demo-account-b', 'WO-1043', 'test-sensor', 'Test sensor response', 1)
ON CONFLICT (account_scope_id, work_order_id, id) DO NOTHING;
