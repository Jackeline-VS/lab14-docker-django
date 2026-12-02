from rest_framework import viewsets

from .models import Product
from .serializers import ProductSerializer


class ProductViewSet(viewsets.ModelViewSet):
    """CRUD completo: GET, POST, PUT, PATCH y DELETE sobre /api/products/."""
    queryset = Product.objects.all()
    serializer_class = ProductSerializer
