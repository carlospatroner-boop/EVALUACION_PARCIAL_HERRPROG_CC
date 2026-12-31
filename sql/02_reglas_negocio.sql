-- Función que suma los subtotales de una compra
CREATE OR REPLACE FUNCTION func_sgc_calcular_total_compra(input_id_compra UUID)
RETURNS NUMERIC(10,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    value_total NUMERIC(10,2);
BEGIN
    SELECT COALESCE(SUM(subtotal), 0)
    INTO value_total
    FROM sgc_tbl_detallecompra
    WHERE id_compra = input_id_compra;

    RETURN value_total;
END;
$$;

-- Trigger 1: aumenta el stock, solo si la compra está completada
CREATE OR REPLACE FUNCTION func_trg_sgc_incrementar_stock()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS(
        SELECT 1 FROM sgc_tbl_compra
        WHERE id_compra = NEW.id_compra AND estado = 'COMPLETADA'
    ) THEN
        UPDATE sgc_tbl_producto
        SET stock = stock + NEW.cantidad
        WHERE id_producto = NEW.id_producto;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sgc_incrementar_stock ON sgc_tbl_detallecompra;
CREATE TRIGGER trg_sgc_incrementar_stock
AFTER INSERT ON sgc_tbl_detallecompra
FOR EACH ROW
EXECUTE FUNCTION func_trg_sgc_incrementar_stock();

-- Trigger 2: actualiza el total cada vez que se agrega un detalle
CREATE OR REPLACE FUNCTION func_trg_sgc_actualizar_total_compra()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE sgc_tbl_compra
    SET total = func_sgc_calcular_total_compra(NEW.id_compra)
    WHERE id_compra = NEW.id_compra;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sgc_actualizar_total_compra ON sgc_tbl_detallecompra;
CREATE TRIGGER trg_sgc_actualizar_total_compra
AFTER INSERT ON sgc_tbl_detallecompra
FOR EACH ROW
EXECUTE FUNCTION func_trg_sgc_actualizar_total_compra();

-- Procedimiento para registrar la compra completa
-- Si un producto está mal, no se guarda nada
CREATE OR REPLACE PROCEDURE proc_sgc_registrar_compra(
    input_id_proveedor UUID,
    input_id_empleado UUID,
    input_numero_factura VARCHAR(30),
    input_detalle_compra JSONB
)
LANGUAGE plpgsql
AS $$
DECLARE
    value_id_compra UUID;
    value_detalle_compra JSONB;
    value_id_producto UUID;
    value_cantidad_prod INTEGER;
    value_costo_unit NUMERIC(10,2);
    value_total NUMERIC(10,2);
    value_error TEXT;
    value_codigo_error TEXT;
BEGIN
    BEGIN
        -- Validaciones
        IF NOT EXISTS(
            SELECT 1 FROM sgc_tbl_proveedor WHERE id_proveedor=input_id_proveedor AND estado=TRUE
        )THEN
            RAISE EXCEPTION 'El proveedor no existe o está en estado inactivo.';
        END IF;

        IF NOT EXISTS(
            SELECT 1 FROM sgc_tbl_empleado WHERE id_empleado=input_id_empleado AND estado=TRUE
        )THEN
            RAISE EXCEPTION 'El empleado no existe o está en estado inactivo.';
        END IF;

        IF input_numero_factura IS NULL OR TRIM(input_numero_factura) = '' THEN
            RAISE EXCEPTION 'El número de factura es obligatorio.';
        END IF;

        IF EXISTS(
            SELECT 1 FROM sgc_tbl_compra WHERE id_proveedor=input_id_proveedor AND numero_factura=input_numero_factura
        )THEN
            RAISE EXCEPTION 'El número de factura ya se encuentra registrado.';
        END IF;

        IF input_detalle_compra IS NULL OR JSONB_TYPEOF(input_detalle_compra) <> 'array' THEN
            RAISE EXCEPTION 'El detalle de compra debe ser un array JSON.';
        END IF;

        IF JSONB_ARRAY_LENGTH(input_detalle_compra) = 0 THEN
            RAISE EXCEPTION 'El detalle de compra está vacío.';
        END IF;

        -- Guardar la cabecera
        INSERT INTO public.sgc_tbl_compra(id_compra, fecha, total, id_proveedor, id_empleado, numero_factura, estado)
        VALUES (uuid_generate_v4(), CURRENT_DATE, 0, input_id_proveedor, input_id_empleado, input_numero_factura, 'COMPLETADA')
        RETURNING id_compra INTO value_id_compra;

        -- Guardar cada producto del JSON
        FOR value_detalle_compra IN
            SELECT value  FROM JSONB_ARRAY_ELEMENTS(input_detalle_compra)
        LOOP
            IF JSONB_TYPEOF(value_detalle_compra) <> 'object' THEN
                RAISE EXCEPTION 'Cada detalle de producto debe ser un objeto JSON';
            END IF;

            value_id_producto := (value_detalle_compra ->> 'id_producto')::UUID;
            value_cantidad_prod := (value_detalle_compra ->> 'cantidad')::INTEGER;
            value_costo_unit := (value_detalle_compra ->> 'costo_unitario')::NUMERIC(10,2);

            IF NOT EXISTS(
                SELECT 1 FROM sgc_tbl_producto WHERE id_producto=value_id_producto AND estado = TRUE
            )THEN
                RAISE EXCEPTION 'El producto % no existe o está en estado inactivo.',value_id_producto;
            END IF;

            IF value_cantidad_prod IS NULL OR value_cantidad_prod <=0 THEN
                RAISE EXCEPTION 'Cantidad no válida para el producto %', value_id_producto;
            END IF;

            IF value_costo_unit IS NULL OR value_costo_unit <=0 OR value_costo_unit = 'NaN'::NUMERIC THEN
                RAISE EXCEPTION 'Costo no válido para el producto %', value_id_producto;
            END IF;

            IF EXISTS(
                SELECT 1 FROM sgc_tbl_detallecompra WHERE id_compra=value_id_compra AND id_producto = value_id_producto
            )THEN
                RAISE EXCEPTION 'El producto % está repetido en la compra.',value_id_producto;
            END IF;

            INSERT INTO public.sgc_tbl_detallecompra(id_det_compra, id_compra, id_producto, cantidad, costo_unitario)
            VALUES (uuid_generate_v4(), value_id_compra, value_id_producto, value_cantidad_prod, value_costo_unit);
        END LOOP;

        -- Aquí los triggers ya actualizaron el stock y el total
        SELECT total INTO value_total
        FROM sgc_tbl_compra
        WHERE id_compra = value_id_compra;

    EXCEPTION
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS
                value_error = MESSAGE_TEXT,
                value_codigo_error = RETURNED_SQLSTATE;

    END;

    IF value_error IS NOT NULL THEN
        ROLLBACK;

        RAISE EXCEPTION USING
            MESSAGE = 'La compra no se registró: ' || value_error,
            ERRCODE = value_codigo_error;

    ELSE
        COMMIT;

        RAISE NOTICE 'La compra fue realizada con éxito. Id: %, total: %', value_id_compra, value_total;
    END IF;

END;
$$;

-- Datos de prueba (inventados)
-- Van después de los triggers para que se calculen el stock y los totales

INSERT INTO sgc_tbl_cliente(id_cliente, cedula, nombre, correo, telefono, direccion) VALUES
    ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1', '1200000001', 'Carlos Vera', 'cvera@example.com', '0990000001', 'Quevedo'),
    ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee2', '1200000002', 'María Zambrano', 'mzambrano@example.com', '0990000002', 'Buena Fe'),
    ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee3', '1200000003', 'Luis Mora', 'lmora@example.com', '0990000003', 'Valencia'),
    ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee4', '1200000004', 'Ana Cedeño', 'acedeno@example.com', '0990000004', 'Mocache'),
    ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee5', '1200000005', 'José Bravo', 'jbravo@example.com', '0990000005', 'Ventanas');

INSERT INTO sgc_tbl_empleado(id_empleado, cedula, nombre, correo, cargo, salario, fecha_contrato) VALUES
    ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', '1300000001', 'Pedro Salas', 'psalas@repuestos.example', 'Bodeguero', 520.00, '2024-01-15'),
    ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', '1300000002', 'Rosa Molina', 'rmolina@repuestos.example', 'Vendedora', 560.00, '2024-02-15'),
    ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3', '1300000003', 'Jorge Ponce', 'jponce@repuestos.example', 'Jefe de compras', 850.00, '2024-03-15'),
    ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa4', '1300000004', 'Elena Ruiz', 'eruiz@repuestos.example', 'Cajera', 500.00, '2024-04-15'),
    ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa5', '1300000005', 'Mario Loor', 'mloor@repuestos.example', 'Administrador', 1100.00, '2024-05-15');

INSERT INTO sgc_tbl_proveedor(id_proveedor, ruc, razon_social, correo, telefono, direccion) VALUES
    ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', '1790000001001', 'Frenos del Litoral S.A.', 'ventas1@proveedor.example', '0980000001', 'Guayaquil'),
    ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', '1790000002001', 'Importadora Motor Andino', 'ventas2@proveedor.example', '0980000002', 'Quito'),
    ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3', '1790000003001', 'Lubricantes del Pacífico', 'ventas3@proveedor.example', '0980000003', 'Manta'),
    ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb4', '1790000004001', 'Baterías Los Ríos', 'ventas4@proveedor.example', '0980000004', 'Quevedo'),
    ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb5', '1790000005001', 'Suspensión Total Cía. Ltda.', 'ventas5@proveedor.example', '0980000005', 'Ambato');

INSERT INTO sgc_tbl_categoria(id_categoria, nombre, descripcion) VALUES
    ('cccccccc-cccc-4ccc-8ccc-ccccccccccc1', 'Frenos', 'Pastillas, discos y líquido de frenos'),
    ('cccccccc-cccc-4ccc-8ccc-ccccccccccc2', 'Motor', 'Filtros, bujías y correas'),
    ('cccccccc-cccc-4ccc-8ccc-ccccccccccc3', 'Lubricantes', 'Aceites y grasas'),
    ('cccccccc-cccc-4ccc-8ccc-ccccccccccc4', 'Eléctrico', 'Baterías, focos y sensores'),
    ('cccccccc-cccc-4ccc-8ccc-ccccccccccc5', 'Suspensión', 'Amortiguadores, rótulas y bujes');

INSERT INTO sgc_tbl_producto(id_producto, id_categoria, codigo, nombre, descripcion, precio, stock) VALUES
    ('dddddddd-dddd-4ddd-8ddd-ddddddddddd1', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1', 'FRE-001', 'Pastillas de freno delanteras', 'Juego de 4 unidades', 9.50, 20),
    ('dddddddd-dddd-4ddd-8ddd-ddddddddddd2', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2', 'MOT-001', 'Filtro de aceite', 'Rosca estándar', 12.00, 30),
    ('dddddddd-dddd-4ddd-8ddd-ddddddddddd3', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc3', 'LUB-001', 'Aceite 20W-50 (galón)', 'Aceite mineral', 18.00, 25),
    ('dddddddd-dddd-4ddd-8ddd-ddddddddddd4', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc4', 'ELE-001', 'Batería 12V 60Ah', 'Libre de mantenimiento', 95.00, 10),
    ('dddddddd-dddd-4ddd-8ddd-ddddddddddd5', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc5', 'SUS-001', 'Amortiguador delantero', 'Hidráulico, por unidad', 48.00, 12);

-- El total de las compras lo pone el trigger
INSERT INTO sgc_tbl_compra(id_compra, fecha, id_proveedor, id_empleado, numero_factura, estado) VALUES
    ('ffffffff-ffff-4fff-8fff-fffffffffff1', '2026-12-01', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3', '001-001-0001', 'COMPLETADA'),
    ('ffffffff-ffff-4fff-8fff-fffffffffff2', '2026-12-02', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', '001-001-0002', 'COMPLETADA'),
    ('ffffffff-ffff-4fff-8fff-fffffffffff3', '2026-12-03', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3', '001-001-0003', 'COMPLETADA'),
    ('ffffffff-ffff-4fff-8fff-fffffffffff4', '2026-12-04', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb4', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3', '001-001-0004', 'PENDIENTE'),
    ('ffffffff-ffff-4fff-8fff-fffffffffff5', '2026-12-05', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb5', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3', '001-001-0005', 'COMPLETADA');

-- La compra 4 está pendiente, por eso no suma stock
INSERT INTO sgc_tbl_detallecompra(id_det_compra, id_compra, id_producto, cantidad, costo_unitario) VALUES
    (uuid_generate_v4(), 'ffffffff-ffff-4fff-8fff-fffffffffff1', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd1', 10, 5.45),
    (uuid_generate_v4(), 'ffffffff-ffff-4fff-8fff-fffffffffff2', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd2', 20, 7.00),
    (uuid_generate_v4(), 'ffffffff-ffff-4fff-8fff-fffffffffff3', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd3', 15, 11.50),
    (uuid_generate_v4(), 'ffffffff-ffff-4fff-8fff-fffffffffff4', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd4', 5, 68.00),
    (uuid_generate_v4(), 'ffffffff-ffff-4fff-8fff-fffffffffff5', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd5', 6, 31.00),
    (uuid_generate_v4(), 'ffffffff-ffff-4fff-8fff-fffffffffff5', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd1', 4, 5.60);

-- Las ventas no tienen trigger, su total se calcula más abajo
INSERT INTO sgc_tbl_venta(id_venta, fecha, id_cliente, id_empleado, numero_factura, estado) VALUES
    ('11111111-1111-4111-8111-111111111111', '2026-12-11', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', '002-001-0001', 'COMPLETADA'),
    ('11111111-1111-4111-8111-111111111112', '2026-12-12', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', '002-001-0002', 'COMPLETADA'),
    ('11111111-1111-4111-8111-111111111113', '2026-12-13', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', '002-001-0003', 'COMPLETADA'),
    ('11111111-1111-4111-8111-111111111114', '2026-12-14', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee4', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', '002-001-0004', 'COMPLETADA'),
    ('11111111-1111-4111-8111-111111111115', '2026-12-15', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee5', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', '002-001-0005', 'PENDIENTE');

INSERT INTO sgc_tbl_detalleventa(id_det_venta, id_venta, id_producto, cantidad, precio_unitario) VALUES
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111111', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd1', 2, 9.50),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111111', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd3', 1, 18.00),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111112', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd2', 1, 12.00),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111113', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd4', 1, 95.00),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111114', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd5', 2, 48.00),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111115', 'dddddddd-dddd-4ddd-8ddd-ddddddddddd3', 2, 18.00);

UPDATE sgc_tbl_venta v
SET total = (SELECT SUM(d.subtotal) FROM sgc_tbl_detalleventa d WHERE d.id_venta = v.id_venta);

UPDATE sgc_tbl_producto p
SET stock = stock - s.vendidas
FROM (
    SELECT d.id_producto, SUM(d.cantidad) AS vendidas
    FROM sgc_tbl_detalleventa d
    JOIN sgc_tbl_venta v ON v.id_venta = d.id_venta
    WHERE v.estado = 'COMPLETADA'
    GROUP BY d.id_producto
) s
WHERE p.id_producto = s.id_producto;

INSERT INTO sgc_tbl_pago(id_pago, id_venta, fecha, monto, metodo_pago, referencia, estado) VALUES
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111111', '2026-12-11', 37.00, 'EFECTIVO', 'Recibo 0001', 'CONFIRMADO'),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111112', '2026-12-12', 12.00, 'TRANSFERENCIA', 'TRX-0002', 'CONFIRMADO'),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111113', '2026-12-13', 50.00, 'TARJETA', 'VOUCHER-0003', 'CONFIRMADO'),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111113', '2026-12-13', 45.00, 'EFECTIVO', 'Recibo 0004', 'CONFIRMADO'),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111114', '2026-12-14', 96.00, 'TRANSFERENCIA', 'TRX-0005', 'CONFIRMADO'),
    (uuid_generate_v4(), '11111111-1111-4111-8111-111111111115', '2026-12-15', 20.00, 'EFECTIVO', 'Recibo 0006', 'PENDIENTE');

-- PRUEBAS
-- Ejecutar una por una, con autocommit activado

-- COMPRA VÁLIDA
-- Stock antes de la compra
SELECT codigo, nombre, stock FROM sgc_tbl_producto ORDER BY codigo;

-- Compra con tres productos
CALL proc_sgc_registrar_compra(
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::UUID,
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::UUID,
    '001-001-0090',
    '[
        {"id_producto": "dddddddd-dddd-4ddd-8ddd-ddddddddddd1", "cantidad": 10, "costo_unitario": 5.45},
        {"id_producto": "dddddddd-dddd-4ddd-8ddd-ddddddddddd2", "cantidad": 5, "costo_unitario": 8.50},
        {"id_producto": "dddddddd-dddd-4ddd-8ddd-ddddddddddd3", "cantidad": 12, "costo_unitario": 10}
    ]'::JSONB
);

-- El stock sube: 10 en FRE-001, 5 en MOT-001 y 12 en LUB-001
SELECT codigo, nombre, stock FROM sgc_tbl_producto ORDER BY codigo;

-- El total debe ser 217.00 (54.50 + 42.50 + 120.00)
SELECT numero_factura, estado, total FROM sgc_tbl_compra WHERE numero_factura = '001-001-0090';

-- La función debe dar lo mismo que el total guardado
SELECT numero_factura, estado, total, func_sgc_calcular_total_compra(id_compra) AS total_funcion
FROM sgc_tbl_compra
ORDER BY numero_factura;

-- COMPRA INVÁLIDA
-- El primer producto está bien pero el segundo tiene cantidad 0, debe dar error
CALL proc_sgc_registrar_compra(
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::UUID,
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::UUID,
    '001-001-0091',
    '[
        {"id_producto": "dddddddd-dddd-4ddd-8ddd-ddddddddddd1", "cantidad": 10, "costo_unitario": 5.45},
        {"id_producto": "dddddddd-dddd-4ddd-8ddd-ddddddddddd2", "cantidad": 0, "costo_unitario": 8.50}
    ]'::JSONB
);

-- No debe aparecer la compra
SELECT numero_factura, estado, total FROM sgc_tbl_compra WHERE numero_factura = '001-001-0091';

-- El stock sigue igual, tampoco se guardó el primer producto
SELECT codigo, nombre, stock FROM sgc_tbl_producto ORDER BY codigo;

-- OTRAS PRUEBAS, todas deben dar error
-- Factura repetida del mismo proveedor
CALL proc_sgc_registrar_compra(
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::UUID,
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::UUID,
    '001-001-0090',
    '[
        {"id_producto": "dddddddd-dddd-4ddd-8ddd-ddddddddddd1", "cantidad": 1, "costo_unitario": 5.45}
    ]'::JSONB
);

-- Producto repetido en la misma compra
CALL proc_sgc_registrar_compra(
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::UUID,
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::UUID,
    '001-001-0092',
    '[
        {"id_producto": "dddddddd-dddd-4ddd-8ddd-ddddddddddd1", "cantidad": 1, "costo_unitario": 5.45},
        {"id_producto": "dddddddd-dddd-4ddd-8ddd-ddddddddddd1", "cantidad": 2, "costo_unitario": 5.45}
    ]'::JSONB
);

-- Compra sin productos
CALL proc_sgc_registrar_compra(
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::UUID,
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::UUID,
    '001-001-0093',
    '[]'::JSONB
);

-- Cédula mal escrita
INSERT INTO sgc_tbl_cliente(id_cliente, cedula, nombre, correo)
VALUES (uuid_generate_v4(), '12AB', 'Cliente de prueba', 'prueba@example.com');

-- Stock negativo
UPDATE sgc_tbl_producto SET stock = -1 WHERE codigo = 'FRE-001';

-- Borrar un proveedor que ya tiene compras
DELETE FROM sgc_tbl_proveedor WHERE id_proveedor = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1';
