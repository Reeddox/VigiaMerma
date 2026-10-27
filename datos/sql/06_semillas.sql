-- =============================================================
-- 06 · Datos de referencia
-- Los días de anticipación son VALORES DE PRUEBA: deben reemplazarse
-- por los del calendario de retiro real (el ETL los actualiza al
-- cargar calendario_retiro.xlsx).
-- =============================================================
INSERT INTO app.rol (nombre, descripcion) VALUES
    ('operativo',     'Personal de sala: listado priorizado, detalle y alertas'),
    ('jefatura',      'Jefatura de departamento: reportes y configuración de umbrales'),
    ('administrador', 'Administración de usuarios, categorías y ETL')
ON CONFLICT (nombre) DO NOTHING;

INSERT INTO app.categoria (codigo, nombre, dias_anticipacion, dias_vpd) VALUES
    ('lacteos',           'Lácteos',             3, 7),
    ('quesos',            'Quesos',              5, 7),
    ('panaderia',         'Panadería',           0, 7),
    ('pasteleria',        'Pastelería',          1, 7),
    ('platos_preparados', 'Platos preparados',   1, 7),
    ('carnes',            'Carnes',              2, 7),
    ('pescados',          'Pescados y mariscos', 1, 7),
    ('frutas_verduras',   'Frutas y verduras',   1, 7),
    ('congelados',        'Congelados',         15, 14)
ON CONFLICT (codigo) DO NOTHING;

INSERT INTO app.umbral_riesgo (categoria_id)
SELECT categoria_id FROM app.categoria
ON CONFLICT (categoria_id) DO NOTHING;

INSERT INTO dw.dim_motivo (codigo, descripcion, es_prevenible) VALUES
    ('vencimiento',        'Producto vencido',                          true),
    ('retiro_calendario',  'Retiro por calendario antes del vencimiento', true),
    ('deterioro',          'Deterioro o daño de calidad',               true),
    ('dano_manipulacion',  'Daño por manipulación',                     true),
    ('rotura_envase',      'Rotura de envase',                          true),
    ('falla_frio',         'Quiebre de cadena de frío',                 false),
    ('otro',               'Otro motivo',                               false)
ON CONFLICT (codigo) DO NOTHING;
