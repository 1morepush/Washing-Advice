"""Reading a shop's page, for somebody deciding whether to buy what is on it.

What comes back is the garment and nothing else: whether they already own one,
and what it would be worn with, is worked out on the phone from a wardrobe this
server never sees.
"""

from __future__ import annotations

import time

from fastapi import APIRouter, Depends

from app.api.v1.dependencies import get_shop_reader
from app.schemas.scan import ScanDiagnostics
from app.schemas.shopping import ShopReadRequest, ShopReadResponse, ShopReadStatus
from app.services.shopping.reading import ShopReader

router = APIRouter(prefix="/shop", tags=["shop"])


@router.post(
    "/read",
    response_model=ShopReadResponse,
    response_model_exclude_none=True,
    summary="Read what a shop's page is selling",
)
async def read_shop_page(
    request: ShopReadRequest,
    reader: ShopReader = Depends(get_shop_reader),
) -> ShopReadResponse:
    started = time.perf_counter()
    result = await reader.read(request.url)
    answered = result.status is ShopReadStatus.OK
    return ShopReadResponse(
        result=result,
        diagnostics=ScanDiagnostics(
            stages_run=[] if result.status is ShopReadStatus.NOT_CONFIGURED else reader.stages,
            stage_answered=reader.stages[-1] if answered else None,
            elapsed_ms=int((time.perf_counter() - started) * 1000),
        ),
    )
