"""Modelos de entrada y salida de la API (documentados en /docs)."""
from __future__ import annotations

from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field

Nivel = Literal["bajo", "medio", "alto"]
Rol = Literal["operativo", "jefatura", "administrador"]
EstadoAlerta = Literal["pendiente", "revisada", "atendida"]
OrigenAlerta = Literal["automatica", "jefatura"]
Instruccion = Literal["retirar", "rebajar", "reubicar", "revisar"]
Accion = Literal["retiro", "rebaja", "reubicacion", "sin_accion"]
EstadoCalculo = Literal["completo", "parcial", "sin_historial"]
OrigenDias = Literal["tabla", "respaldo", "area"]
OrigenProducto = Literal["real", "simulado"]


class Token(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expira_en: int = Field(description="Segundos de validez del token")
    usuario: "Usuario"


class Area(BaseModel):
    """Un área de la tienda: una categoría de productos (RF-37)."""
    codigo: str = Field(description="Código de la categoría, p. ej. lacteos")
    nombre: str


class Usuario(BaseModel):
    usuario_id: int
    username: str
    nombre: str
    email: str | None = None
    rol: Rol
    activo: bool = True
    areas: list[Area] = Field(default_factory=list, description="Áreas asignadas al usuario (RF-37)")


class AreasCambio(BaseModel):
    """Reemplaza las áreas de un usuario. Una lista vacía le quita todas."""
    areas: list[str] = Field(description="Códigos de categoría, p. ej. [\"carnes\", \"lacteos\"]")


class UsuarioNuevo(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    username: str = Field(min_length=3, max_length=50, pattern=r"^[a-zA-Z0-9._-]+$")
    nombre: str = Field(min_length=2, max_length=100)
    email: EmailStr | None = None
    rol: Rol = "operativo"
    clave: str = Field(min_length=8, max_length=72, description="Mínimo 8 caracteres")


class UsuarioCambios(BaseModel):
    nombre: str | None = Field(default=None, min_length=2, max_length=100)
    rol: Rol | None = None
    activo: bool | None = None
    clave: str | None = Field(default=None, min_length=8, max_length=72)


class ProductoRiesgo(BaseModel):
    """Una fila del listado priorizado (RF-29)."""
    sku: str
    descripcion: str
    categoria: str
    unidad_medida: str
    stock: float
    lotes: int = Field(description="Cantidad de lotes con stock")
    fecha_vencimiento: date | None = Field(description="Vencimiento del lote que vence primero")
    dhr: int | None = Field(description="Días hasta retiro del lote que vence primero")
    ur: float = Field(description="Unidades en riesgo (suma de los lotes)")
    ir: float = Field(description="Índice de riesgo, entre 0 y 1")
    nivel: Nivel
    estado_calculo: Literal["completo", "parcial"] = Field(
        "completo", description="parcial: la VPD usa menos de n días (producto nuevo o con días sin inventario)")
    dias_historial: int = Field(description="Días con inventario dentro de la ventana de la VPD")


class ResumenNiveles(BaseModel):
    alto: int = 0
    medio: int = 0
    bajo: int = 0
    sin_historial: int = Field(0, description="Productos sin historial: no tienen índice y no aparecen en la lista")


class ListadoRiesgo(BaseModel):
    fecha_calculo: date | None
    actualizado_en: datetime | None = Field(description="Hora del último cálculo, en hora de Chile")
    total: int
    resumen: ResumenNiveles
    productos: list[ProductoRiesgo]


class ProductoBusqueda(BaseModel):
    sku: str
    descripcion: str
    categoria: str
    marca: str | None
    unidad_medida: str
    stock: float | None = Field(description="Stock del último cierre cargado")
    nivel: Nivel | None


class LoteRiesgo(BaseModel):
    """Detalle por lote: cuántas unidades alcanzan a venderse antes del retiro (FEFO) y cuántas retirar."""
    lote: str
    fecha_vencimiento: date
    fecha_retiro: date
    dhr: int = Field(description="Días hasta el retiro del lote")
    stock: float
    unidades_vendibles: float
    ur: float = Field(description="Unidades del lote que habrá que retirar si no se actúa")


class DetalleProducto(BaseModel):
    """Detalle del producto con las variables que explican su índice (RF-03, RF-04, RF-27, RF-34)."""
    sku: str
    descripcion: str
    categoria: str
    marca: str | None
    unidad_medida: str
    costo_unitario: float | None
    fecha_calculo: date | None
    stock: float | None
    fecha_vencimiento: date | None = Field(description="Vencimiento del lote que vence primero")
    dias_hasta_vencimiento: int | None = Field(description="Días restantes de vida útil")
    dias_anticipacion: int = Field(description="Días de anticipación vigentes: los del producto si los tiene; "
                                               "si no, los de su categoría")
    fecha_retiro: date | None
    dhr: int | None = Field(description="Días hasta retiro")
    vpd: float | None = Field(description="Venta promedio diaria")
    dias_vpd: int = Field(description="n: días usados para la VPD")
    dc: float | None = Field(description="Días de cobertura (vacío si no hay ventas)")
    ur: float | None = Field(description="Unidades en riesgo")
    ir: float | None = Field(description="Índice de riesgo")
    nivel: Nivel | None
    umbral_medio: float | None
    umbral_alto: float | None
    merma_30_dias: float = Field(description="Unidades mermadas en los últimos 30 días")
    merma_30_dias_costo: float = Field(description="Costo de la merma de los últimos 30 días ($)")
    lotes: list[LoteRiesgo] = Field(default_factory=list, description="Lotes con stock, del que vence primero al último")
    # Agregados en el paso 6c (base mixta); los anteriores no cambian
    estado_calculo: EstadoCalculo | None = Field(
        None, description="completo, parcial o sin_historial (sin índice: indicadores en null); "
                          "null si el producto aún no tiene cálculo")
    dias_historial: int | None = Field(None, description="Días con inventario dentro de la ventana de la VPD")
    ean: str | None = Field(None, description="Código de barras (8 a 14 dígitos, con sus ceros iniciales)")
    tipo_retiro: str | None = Field(None, description="Fila de la tabla de retiro que define los días de anticipación")
    origen_dias: OrigenDias | None = Field(
        None, description="tabla: tabla de retiro de la tienda; respaldo: valor de respaldo del área; "
                          "area: el producto usa el calendario de su categoría; null: sin dato")
    origen: OrigenProducto | None = Field(None, description="real (producto de la sucursal) o simulado")


class DiaHistorial(BaseModel):
    fecha: date
    stock: float | None
    ventas: float
    merma: float


class HistorialProducto(BaseModel):
    sku: str
    desde: date
    hasta: date
    dias: list[DiaHistorial]


class Alerta(BaseModel):
    alerta_id: int
    fecha: date
    sku: str
    descripcion: str
    categoria: str
    area: str = Field(description="Código del área (categoría) del producto")
    unidad_medida: str
    indice_riesgo: float
    unidades_riesgo: float
    estado: EstadoAlerta
    origen: OrigenAlerta = Field(description="automatica: la crea el ETL; jefatura: la envía la jefatura")
    instruccion: Instruccion | None = Field(None, description="Última instrucción de la jefatura")
    comentario: str | None = Field(None, description="Comentario de la jefatura")
    lote: str | None = Field(None, description="Lote al que se refiere la instrucción")
    enviada_por: str | None = Field(None, description="Nombre de quien envió la instrucción")
    enviada_en: datetime | None = None
    atendida_por: str | None = Field(None, description="Nombre de quien la marcó como revisada o atendida")
    accion: Accion | None = Field(None, description="Acción registrada al atenderla")
    unidades_accion: float | None = None
    comentario_atencion: str | None = None
    actualizada_en: datetime


class AlertaNueva(BaseModel):
    """Alerta enviada por la jefatura (RF-39)."""
    model_config = ConfigDict(str_strip_whitespace=True)
    sku: str = Field(min_length=1, max_length=20)
    instruccion: Instruccion
    comentario: str | None = Field(None, max_length=500)
    lote: str | None = Field(None, max_length=30)


class AlertaCambio(BaseModel):
    """Cambio de estado. Para marcarla como atendida hay que indicar la acción realizada (RF-39)."""
    model_config = ConfigDict(str_strip_whitespace=True)
    estado: Literal["revisada", "atendida"]
    accion: Accion | None = None
    unidades: float | None = Field(None, ge=0, description="Unidades retiradas, rebajadas o reubicadas")
    comentario: str | None = Field(None, max_length=500)


class NotificacionNueva(BaseModel):
    """Aviso general de la jefatura al personal de sala (RF-40)."""
    model_config = ConfigDict(str_strip_whitespace=True)
    area: str = Field(min_length=1, max_length=40,
                      description='Código del área (p. ej. lacteos), o "todas" para enviarla a todas las áreas')
    titulo: str = Field(min_length=1, max_length=65)
    mensaje: str = Field(min_length=1, max_length=240)


class NotificacionEnviada(BaseModel):
    areas: list[str] = Field(description="Códigos de las áreas a cuyo tema se envió")
    enviadas: int = Field(description="Notificaciones que Firebase aceptó (0 si no está configurado)")
    configuradas: bool = Field(description="false si la API no tiene FIREBASE_CREDENCIALES: no se envía nada")


class Salud(BaseModel):
    estado: str
    base_datos: str
    ultima_carga: datetime | None = None
