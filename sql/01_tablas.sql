-- Crear la base de datos (ejecutar primero esta línea)
CREATE DATABASE bd_repuestos_automotrices;

-- Conectarse a bd_repuestos_automotrices y ejecutar lo que sigue

-- Extensión para generar los UUID
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Tablas
CREATE TABLE sgc_tbl_cliente(
    id_cliente UUID PRIMARY KEY,
    cedula CHAR(10) NOT NULL UNIQUE,
    nombre VARCHAR(150) NOT NULL,
    correo VARCHAR(150) NOT NULL UNIQUE,
    telefono CHAR(10),
    direccion VARCHAR(200),
    estado BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT chk_sgc_tbl_cliente_cedula
        CHECK (cedula ~ '^[0-9]{10}$')
);

CREATE TABLE sgc_tbl_empleado(
    id_empleado UUID PRIMARY KEY,
    cedula CHAR(10) NOT NULL UNIQUE,
    nombre VARCHAR(150) NOT NULL,
    correo VARCHAR(150) NOT NULL UNIQUE,
    cargo VARCHAR(100) NOT NULL,
    salario NUMERIC(10,2) NOT NULL,
    fecha_contrato DATE NOT NULL DEFAULT CURRENT_DATE,
    estado BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT chk_sgc_tbl_empleado_cedula
        CHECK (cedula ~ '^[0-9]{10}$'),
    CONSTRAINT chk_sgc_tbl_empleado_salario
        CHECK (salario > 0)
);

CREATE TABLE sgc_tbl_proveedor(
    id_proveedor UUID PRIMARY KEY,
    ruc CHAR(13) NOT NULL UNIQUE,
    razon_social VARCHAR(150) NOT NULL,
    correo VARCHAR(150) NOT NULL UNIQUE,
    telefono CHAR(10),
    direccion VARCHAR(200),
    estado BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT chk_sgc_tbl_proveedor_ruc
        CHECK (ruc ~ '^[0-9]{13}$')
);

CREATE TABLE sgc_tbl_categoria(
    id_categoria UUID PRIMARY KEY,
    nombre VARCHAR(150) NOT NULL UNIQUE,
    descripcion TEXT,
    estado BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE sgc_tbl_producto(
    id_producto UUID PRIMARY KEY,
    id_categoria UUID NOT NULL,
    codigo VARCHAR(20) NOT NULL UNIQUE,
    nombre VARCHAR(150) NOT NULL,
    descripcion TEXT,
    precio NUMERIC(10,2) NOT NULL,
    stock INTEGER NOT NULL DEFAULT 0,
    estado BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT fk_sgc_tbl_producto_sgc_tbl_categoria
        FOREIGN KEY (id_categoria)
        REFERENCES sgc_tbl_categoria(id_categoria)
        ON DELETE RESTRICT,
    CONSTRAINT chk_sgc_tbl_producto_precio
        CHECK (precio > 0),
    CONSTRAINT chk_sgc_tbl_producto_stock
        CHECK (stock >= 0)
);

CREATE TABLE sgc_tbl_compra(
    id_compra UUID PRIMARY KEY,
    fecha DATE NOT NULL DEFAULT CURRENT_DATE,
    total NUMERIC(10,2) NOT NULL DEFAULT 0,
    id_proveedor UUID NOT NULL,
    id_empleado UUID NOT NULL,
    numero_factura VARCHAR(30) NOT NULL,
    estado VARCHAR(15) NOT NULL,
    CONSTRAINT fk_sgc_tbl_compra_sgc_tbl_proveedor
        FOREIGN KEY (id_proveedor)
        REFERENCES sgc_tbl_proveedor(id_proveedor)
        ON DELETE RESTRICT,
    CONSTRAINT fk_sgc_tbl_compra_sgc_tbl_empleado
        FOREIGN KEY (id_empleado)
        REFERENCES sgc_tbl_empleado(id_empleado)
        ON DELETE RESTRICT,
    CONSTRAINT chk_sgc_tbl_compra_total
        CHECK (total >= 0),
    CONSTRAINT uq_sgc_tbl_compra_pf
        UNIQUE (id_proveedor, numero_factura),
    CONSTRAINT chk_sgc_tbl_compra_estado
        CHECK (estado IN ('PENDIENTE','COMPLETADA','ANULADA'))
);

CREATE TABLE sgc_tbl_detallecompra(
    id_det_compra UUID PRIMARY KEY,
    id_compra UUID NOT NULL,
    id_producto UUID NOT NULL,
    cantidad INTEGER NOT NULL,
    costo_unitario NUMERIC(10,2) NOT NULL,
    subtotal NUMERIC(10,2) GENERATED ALWAYS AS (cantidad * costo_unitario) STORED,
    CONSTRAINT fk_sgc_tbl_detallecompra_sgc_tbl_compra
        FOREIGN KEY (id_compra)
        REFERENCES sgc_tbl_compra(id_compra)
        ON DELETE RESTRICT,
    CONSTRAINT fk_sgc_tbl_detallecompra_sgc_tbl_producto
        FOREIGN KEY (id_producto)
        REFERENCES sgc_tbl_producto(id_producto)
        ON DELETE RESTRICT,
    CONSTRAINT chk_sgc_tbl_detallecompra_cantidad
        CHECK (cantidad > 0),
    CONSTRAINT chk_sgc_tbl_detallecompra_costo_unitario
        CHECK (costo_unitario > 0),
    CONSTRAINT uq_sgc_tbl_detallecompra_ip
        UNIQUE (id_compra, id_producto)
);

CREATE TABLE sgc_tbl_venta(
    id_venta UUID PRIMARY KEY,
    fecha DATE NOT NULL DEFAULT CURRENT_DATE,
    total NUMERIC(10,2) NOT NULL DEFAULT 0,
    id_cliente UUID NOT NULL,
    id_empleado UUID NOT NULL,
    numero_factura VARCHAR(30) NOT NULL,
    estado VARCHAR(15) NOT NULL,
    CONSTRAINT fk_sgc_tbl_venta_sgc_tbl_cliente
        FOREIGN KEY (id_cliente)
        REFERENCES sgc_tbl_cliente(id_cliente)
        ON DELETE RESTRICT,
    CONSTRAINT fk_sgc_tbl_venta_sgc_tbl_empleado
        FOREIGN KEY (id_empleado)
        REFERENCES sgc_tbl_empleado(id_empleado)
        ON DELETE RESTRICT,
    CONSTRAINT uq_sgc_tbl_venta_numero_factura
        UNIQUE (numero_factura),
    CONSTRAINT chk_sgc_tbl_venta_total
        CHECK (total >= 0),
    CONSTRAINT chk_sgc_tbl_venta_estado
        CHECK (estado IN ('PENDIENTE','COMPLETADA','ANULADA'))
);

CREATE TABLE sgc_tbl_detalleventa(
    id_det_venta UUID PRIMARY KEY,
    id_venta UUID NOT NULL,
    id_producto UUID NOT NULL,
    cantidad INTEGER NOT NULL,
    precio_unitario NUMERIC(10,2) NOT NULL,
    subtotal NUMERIC(10,2) GENERATED ALWAYS AS (cantidad * precio_unitario) STORED,
    CONSTRAINT fk_sgc_tbl_detalleventa_sgc_tbl_venta
        FOREIGN KEY (id_venta)
        REFERENCES sgc_tbl_venta(id_venta)
        ON DELETE RESTRICT,
    CONSTRAINT fk_sgc_tbl_detalleventa_sgc_tbl_producto
        FOREIGN KEY (id_producto)
        REFERENCES sgc_tbl_producto(id_producto)
        ON DELETE RESTRICT,
    CONSTRAINT chk_sgc_tbl_detalleventa_cantidad
        CHECK (cantidad > 0),
    CONSTRAINT chk_sgc_tbl_detalleventa_precio_unitario
        CHECK (precio_unitario > 0),
    CONSTRAINT uq_sgc_tbl_detalleventa_ip
        UNIQUE (id_venta, id_producto)
);

CREATE TABLE sgc_tbl_pago(
    id_pago UUID PRIMARY KEY,
    id_venta UUID NOT NULL,
    fecha DATE NOT NULL DEFAULT CURRENT_DATE,
    monto NUMERIC(10,2) NOT NULL,
    metodo_pago VARCHAR(20) NOT NULL,
    referencia VARCHAR(300) NOT NULL,
    estado VARCHAR(20) NOT NULL DEFAULT 'CONFIRMADO',
    CONSTRAINT fk_sgc_tbl_pago_sgc_tbl_venta
        FOREIGN KEY (id_venta)
        REFERENCES sgc_tbl_venta(id_venta)
        ON DELETE RESTRICT,
    CONSTRAINT chk_sgc_tbl_pago_monto
        CHECK (monto > 0),
    CONSTRAINT chk_sgc_tbl_pago_estado
        CHECK (estado IN ('PENDIENTE','CONFIRMADO','ANULADO'))
);

-- Descripciones para el diccionario de datos

COMMENT ON TABLE sgc_tbl_cliente IS 'Clientes que compran repuestos';
COMMENT ON COLUMN sgc_tbl_cliente.id_cliente IS 'Identificador del cliente';
COMMENT ON COLUMN sgc_tbl_cliente.cedula IS 'Cédula, 10 dígitos, única';
COMMENT ON COLUMN sgc_tbl_cliente.nombre IS 'Nombre completo';
COMMENT ON COLUMN sgc_tbl_cliente.correo IS 'Correo electrónico, único';
COMMENT ON COLUMN sgc_tbl_cliente.telefono IS 'Teléfono de contacto';
COMMENT ON COLUMN sgc_tbl_cliente.direccion IS 'Dirección domiciliaria';
COMMENT ON COLUMN sgc_tbl_cliente.estado IS 'TRUE activo, FALSE inactivo';

COMMENT ON TABLE sgc_tbl_empleado IS 'Empleados que registran compras y ventas';
COMMENT ON COLUMN sgc_tbl_empleado.id_empleado IS 'Identificador del empleado';
COMMENT ON COLUMN sgc_tbl_empleado.cedula IS 'Cédula, 10 dígitos, única';
COMMENT ON COLUMN sgc_tbl_empleado.nombre IS 'Nombre completo';
COMMENT ON COLUMN sgc_tbl_empleado.correo IS 'Correo electrónico, único';
COMMENT ON COLUMN sgc_tbl_empleado.cargo IS 'Cargo que desempeña';
COMMENT ON COLUMN sgc_tbl_empleado.salario IS 'Salario mensual, mayor que 0';
COMMENT ON COLUMN sgc_tbl_empleado.fecha_contrato IS 'Fecha de contratación';
COMMENT ON COLUMN sgc_tbl_empleado.estado IS 'TRUE activo, FALSE inactivo';

COMMENT ON TABLE sgc_tbl_proveedor IS 'Proveedores de repuestos';
COMMENT ON COLUMN sgc_tbl_proveedor.id_proveedor IS 'Identificador del proveedor';
COMMENT ON COLUMN sgc_tbl_proveedor.ruc IS 'RUC, 13 dígitos, único';
COMMENT ON COLUMN sgc_tbl_proveedor.razon_social IS 'Razón social';
COMMENT ON COLUMN sgc_tbl_proveedor.correo IS 'Correo electrónico, único';
COMMENT ON COLUMN sgc_tbl_proveedor.telefono IS 'Teléfono de contacto';
COMMENT ON COLUMN sgc_tbl_proveedor.direccion IS 'Dirección del proveedor';
COMMENT ON COLUMN sgc_tbl_proveedor.estado IS 'TRUE activo, FALSE inactivo';

COMMENT ON TABLE sgc_tbl_categoria IS 'Categorías de repuestos';
COMMENT ON COLUMN sgc_tbl_categoria.id_categoria IS 'Identificador de la categoría';
COMMENT ON COLUMN sgc_tbl_categoria.nombre IS 'Nombre de la categoría, único';
COMMENT ON COLUMN sgc_tbl_categoria.descripcion IS 'Descripción de la categoría';
COMMENT ON COLUMN sgc_tbl_categoria.estado IS 'TRUE activa, FALSE inactiva';

COMMENT ON TABLE sgc_tbl_producto IS 'Repuestos que comercializa la empresa';
COMMENT ON COLUMN sgc_tbl_producto.id_producto IS 'Identificador del producto';
COMMENT ON COLUMN sgc_tbl_producto.id_categoria IS 'Categoría a la que pertenece';
COMMENT ON COLUMN sgc_tbl_producto.codigo IS 'Código interno, único';
COMMENT ON COLUMN sgc_tbl_producto.nombre IS 'Nombre del repuesto';
COMMENT ON COLUMN sgc_tbl_producto.descripcion IS 'Descripción del repuesto';
COMMENT ON COLUMN sgc_tbl_producto.precio IS 'Precio de venta, mayor que 0';
COMMENT ON COLUMN sgc_tbl_producto.stock IS 'Existencias disponibles, nunca negativas';
COMMENT ON COLUMN sgc_tbl_producto.estado IS 'TRUE activo, FALSE inactivo';

COMMENT ON TABLE sgc_tbl_compra IS 'Cabecera de las compras a proveedores';
COMMENT ON COLUMN sgc_tbl_compra.id_compra IS 'Identificador de la compra';
COMMENT ON COLUMN sgc_tbl_compra.fecha IS 'Fecha de la compra';
COMMENT ON COLUMN sgc_tbl_compra.total IS 'Suma de subtotales, mantenida por trigger';
COMMENT ON COLUMN sgc_tbl_compra.id_proveedor IS 'Proveedor que emite la factura';
COMMENT ON COLUMN sgc_tbl_compra.id_empleado IS 'Empleado que registra la compra';
COMMENT ON COLUMN sgc_tbl_compra.numero_factura IS 'Número de factura, único por proveedor';
COMMENT ON COLUMN sgc_tbl_compra.estado IS 'PENDIENTE, COMPLETADA o ANULADA';

COMMENT ON TABLE sgc_tbl_detallecompra IS 'Productos incluidos en cada compra';
COMMENT ON COLUMN sgc_tbl_detallecompra.id_det_compra IS 'Identificador del detalle';
COMMENT ON COLUMN sgc_tbl_detallecompra.id_compra IS 'Compra a la que pertenece';
COMMENT ON COLUMN sgc_tbl_detallecompra.id_producto IS 'Producto comprado, sin repetirse en la compra';
COMMENT ON COLUMN sgc_tbl_detallecompra.cantidad IS 'Unidades compradas, mayor que 0';
COMMENT ON COLUMN sgc_tbl_detallecompra.costo_unitario IS 'Costo por unidad, mayor que 0';
COMMENT ON COLUMN sgc_tbl_detallecompra.subtotal IS 'Columna generada: cantidad * costo_unitario';

COMMENT ON TABLE sgc_tbl_venta IS 'Cabecera de las ventas a clientes';
COMMENT ON COLUMN sgc_tbl_venta.id_venta IS 'Identificador de la venta';
COMMENT ON COLUMN sgc_tbl_venta.fecha IS 'Fecha de la venta';
COMMENT ON COLUMN sgc_tbl_venta.total IS 'Valor total de la venta';
COMMENT ON COLUMN sgc_tbl_venta.id_cliente IS 'Cliente que compra';
COMMENT ON COLUMN sgc_tbl_venta.id_empleado IS 'Empleado que registra la venta';
COMMENT ON COLUMN sgc_tbl_venta.numero_factura IS 'Número de factura, único';
COMMENT ON COLUMN sgc_tbl_venta.estado IS 'PENDIENTE, COMPLETADA o ANULADA';

COMMENT ON TABLE sgc_tbl_detalleventa IS 'Productos incluidos en cada venta';
COMMENT ON COLUMN sgc_tbl_detalleventa.id_det_venta IS 'Identificador del detalle';
COMMENT ON COLUMN sgc_tbl_detalleventa.id_venta IS 'Venta a la que pertenece';
COMMENT ON COLUMN sgc_tbl_detalleventa.id_producto IS 'Producto vendido, sin repetirse en la venta';
COMMENT ON COLUMN sgc_tbl_detalleventa.cantidad IS 'Unidades vendidas, mayor que 0';
COMMENT ON COLUMN sgc_tbl_detalleventa.precio_unitario IS 'Precio por unidad, mayor que 0';
COMMENT ON COLUMN sgc_tbl_detalleventa.subtotal IS 'Columna generada: cantidad * precio_unitario';

COMMENT ON TABLE sgc_tbl_pago IS 'Pagos recibidos por cada venta';
COMMENT ON COLUMN sgc_tbl_pago.id_pago IS 'Identificador del pago';
COMMENT ON COLUMN sgc_tbl_pago.id_venta IS 'Venta que se paga';
COMMENT ON COLUMN sgc_tbl_pago.fecha IS 'Fecha del pago';
COMMENT ON COLUMN sgc_tbl_pago.monto IS 'Valor pagado, mayor que 0';
COMMENT ON COLUMN sgc_tbl_pago.metodo_pago IS 'Efectivo, tarjeta, transferencia, etc.';
COMMENT ON COLUMN sgc_tbl_pago.referencia IS 'Comprobante o referencia del pago';
COMMENT ON COLUMN sgc_tbl_pago.estado IS 'PENDIENTE, CONFIRMADO o ANULADO';

-- Diccionario de datos
SELECT
    c.table_name AS tabla,
    c.ordinal_position AS posicion,
    c.column_name AS atributo,
    c.data_type AS tipo_dato,
    c.character_maximum_length AS longitud,
    c.numeric_precision AS precision,
    c.numeric_scale AS escala,
    c.is_nullable AS permite_nulos,
    c.column_default AS valor_predeterminado,

    COL_DESCRIPTION(
        t.oid,
        a.attnum
    ) AS descripcion

FROM information_schema.columns c

INNER JOIN pg_namespace n
    ON n.nspname = c.table_schema

INNER JOIN pg_class t
    ON t.relname = c.table_name
    AND t.relnamespace = n.oid

INNER JOIN pg_attribute a
    ON a.attrelid = t.oid
    AND a.attname = c.column_name

WHERE c.table_schema = 'public'
    AND t.relkind IN ('r', 'p')

ORDER BY
    c.table_name,
    c.ordinal_position;
